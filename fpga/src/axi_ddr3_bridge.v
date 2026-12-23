// AXI3 (32-bit data) to Gowin Native DDR3 (128-bit data) bridge.
// Runs in the same clock domain as the DDR3 user clock (clk_out, 50MHz).
// Supports single-beat and burst (up to 8 beats) reads/writes.
module axi_ddr3_bridge(
    input  wire         clk,
    input  wire         rst,

    // AXI3 slave
    input  wire [3:0]   s_arid,
    input  wire [31:0]  s_araddr,
    input  wire [3:0]   s_arlen,
    input  wire [2:0]   s_arsize,
    input  wire         s_arvalid,
    output wire         s_arready,
    output wire [3:0]   s_rid,
    output wire [31:0]  s_rdata,
    output wire [1:0]   s_rresp,
    output wire         s_rlast,
    output wire         s_rvalid,
    input  wire         s_rready,

    input  wire [3:0]   s_awid,
    input  wire [31:0]  s_awaddr,
    input  wire [3:0]   s_awlen,
    input  wire [2:0]   s_awsize,
    input  wire         s_awvalid,
    output wire         s_awready,
    input  wire [3:0]   s_wid,
    input  wire [31:0]  s_wdata,
    input  wire [3:0]   s_wstrb,
    input  wire         s_wlast,
    input  wire         s_wvalid,
    output wire         s_wready,
    output wire [3:0]   s_bid,
    output wire [1:0]   s_bresp,
    output wire         s_bvalid,
    input  wire         s_bready,

    // Native DDR3 interface
    output reg  [2:0]   ddr_cmd,
    output wire         ddr_cmd_en,
    output wire [27:0]  ddr_addr,
    input  wire         ddr_cmd_ready,
    output wire [127:0] ddr_wr_data,
    output wire         ddr_wr_data_en,
    output wire         ddr_wr_data_end,
    output wire [15:0]  ddr_wr_data_mask,
    input  wire         ddr_wr_data_rdy,
    input  wire [127:0] ddr_rd_data,
    input  wire         ddr_rd_data_valid
);
    localparam ST_IDLE    = 3'd0;
    localparam ST_RD_CMD  = 3'd1;
    localparam ST_RD_WAIT = 3'd2;
    localparam ST_R_STREM = 3'd3;
    localparam ST_WR_DATA = 3'd4;
    localparam ST_WR_CMD  = 3'd5;
    localparam ST_B_RESP  = 3'd6;

    reg [2:0] state;

    // Read state
    reg [3:0]  r_id;
    reg [23:0] r_base_line;
    reg [1:0]  r_start_word;
    reg [3:0]  r_len;
    reg [2:0]  r_nlines;
    reg [2:0]  r_line_idx;
    reg [3:0]  r_beat;
    reg [31:0] rbuf [0:7];

    // Write state
    reg [3:0]  w_id;
    reg [23:0] w_base_line;
    reg [1:0]  w_start_word;
    reg [3:0]  w_len;
    reg [2:0]  w_nlines;
    reg [2:0]  w_line_idx;
    reg [3:0]  w_beat;
    reg [127:0] wd0, wd1;
    reg [15:0]  wm0, wm1;
    reg         w_cmd_done, w_data_done;

    wire [4:0] r_flat = {3'd0, r_start_word} + {1'b0, r_beat};
    wire [4:0] w_flat = {3'd0, w_start_word} + {1'b0, w_beat};

    // AXI response wires
    assign s_arready = (state == ST_IDLE);
    assign s_awready = (state == ST_IDLE) && !s_arvalid;
    assign s_wready  = (state == ST_WR_DATA);

    assign s_rid   = r_id;
    assign s_rdata = rbuf[r_flat[2:0]];
    assign s_rresp = 2'b00;
    assign s_rlast = (state == ST_R_STREM) && (r_beat == r_len);
    assign s_rvalid = (state == ST_R_STREM);

    assign s_bid   = w_id;
    assign s_bresp = 2'b00;
    assign s_bvalid = (state == ST_B_RESP);

    // Native command outputs
    always @(*) begin
        if (state == ST_RD_CMD)
            ddr_cmd = 3'b001; // read
        else
            ddr_cmd = 3'b000; // write
    end
    assign ddr_cmd_en = (state == ST_RD_CMD) ||
                        ((state == ST_WR_CMD) && !w_cmd_done);
    assign ddr_addr = (state == ST_RD_CMD)
                      ? {1'b0, (r_base_line + {21'd0, r_line_idx}), 3'b000}
                      : {1'b0, (w_base_line + {21'd0, w_line_idx}), 3'b000};

    assign ddr_wr_data      = (w_line_idx == 3'd0) ? wd0 : wd1;
    assign ddr_wr_data_mask = (w_line_idx == 3'd0) ? wm0 : wm1;
    assign ddr_wr_data_en   = (state == ST_WR_CMD) && !w_data_done;
    assign ddr_wr_data_end  = (state == ST_WR_CMD) && !w_data_done;

    integer i;
    always @(posedge clk) begin
        if (rst) begin
            state      <= ST_IDLE;
            r_id       <= 4'd0;
            r_base_line<= 24'd0;
            r_start_word<=2'd0;
            r_len      <= 4'd0;
            r_nlines   <= 3'd0;
            r_line_idx <= 3'd0;
            r_beat     <= 4'd0;
            w_id       <= 4'd0;
            w_base_line<= 24'd0;
            w_start_word<=2'd0;
            w_len      <= 4'd0;
            w_nlines   <= 3'd0;
            w_line_idx <= 3'd0;
            w_beat     <= 4'd0;
            wd0        <= 128'd0;
            wd1        <= 128'd0;
            wm0        <= 16'hFFFF;
            wm1        <= 16'hFFFF;
            w_cmd_done <= 1'b0;
            w_data_done<= 1'b0;
            for (i = 0; i < 8; i = i + 1)
                rbuf[i] <= 32'd0;
        end else begin
            case (state)
                ST_IDLE: begin
                    if (s_arvalid) begin
                        r_id        <= s_arid;
                        r_base_line <= s_araddr[27:4];
                        r_start_word<= s_araddr[3:2];
                        r_len       <= s_arlen;
                        r_nlines    <= ({1'b0, s_araddr[3:2]} + s_arlen + 5'd4) >> 2;
                        r_line_idx  <= 3'd0;
                        state       <= ST_RD_CMD;
                    end else if (s_awvalid) begin
                        w_id        <= s_awid;
                        w_base_line <= s_awaddr[27:4];
                        w_start_word<= s_awaddr[3:2];
                        w_len       <= s_awlen;
                        w_nlines    <= ({1'b0, s_awaddr[3:2]} + s_awlen + 5'd4) >> 2;
                        w_line_idx  <= 3'd0;
                        w_beat      <= 4'd0;
                        wd0         <= 128'd0;
                        wd1         <= 128'd0;
                        wm0         <= 16'hFFFF;
                        wm1         <= 16'hFFFF;
                        w_cmd_done  <= 1'b0;
                        w_data_done <= 1'b0;
                        state       <= ST_WR_DATA;
                    end
                end

                ST_RD_CMD: begin
                    if (ddr_cmd_ready)
                        state <= ST_RD_WAIT;
                end

                ST_RD_WAIT: begin
                    if (ddr_rd_data_valid) begin
                        rbuf[r_line_idx * 4 + 0] <= ddr_rd_data[31:0];
                        rbuf[r_line_idx * 4 + 1] <= ddr_rd_data[63:32];
                        rbuf[r_line_idx * 4 + 2] <= ddr_rd_data[95:64];
                        rbuf[r_line_idx * 4 + 3] <= ddr_rd_data[127:96];
                        if (r_line_idx + 3'd1 == r_nlines) begin
                            r_beat <= 4'd0;
                            state  <= ST_R_STREM;
                        end else begin
                            r_line_idx <= r_line_idx + 3'd1;
                            state      <= ST_RD_CMD;
                        end
                    end
                end

                ST_R_STREM: begin
                    if (s_rready) begin
                        if (r_beat == r_len)
                            state <= ST_IDLE;
                        else
                            r_beat <= r_beat + 4'd1;
                    end
                end

                ST_WR_DATA: begin
                    if (s_wvalid) begin
                        if (w_flat[3:2] == 2'd0) begin
                            case (w_flat[1:0])
                                2'd0: begin wd0[31:0]  <= s_wdata; wm0[3:0]   <= ~s_wstrb; end
                                2'd1: begin wd0[63:32] <= s_wdata; wm0[7:4]   <= ~s_wstrb; end
                                2'd2: begin wd0[95:64] <= s_wdata; wm0[11:8]  <= ~s_wstrb; end
                                2'd3: begin wd0[127:96]<= s_wdata; wm0[15:12] <= ~s_wstrb; end
                            endcase
                        end else begin
                            case (w_flat[1:0])
                                2'd0: begin wd1[31:0]  <= s_wdata; wm1[3:0]   <= ~s_wstrb; end
                                2'd1: begin wd1[63:32] <= s_wdata; wm1[7:4]   <= ~s_wstrb; end
                                2'd2: begin wd1[95:64] <= s_wdata; wm1[11:8]  <= ~s_wstrb; end
                                2'd3: begin wd1[127:96]<= s_wdata; wm1[15:12] <= ~s_wstrb; end
                            endcase
                        end
                        w_beat <= w_beat + 4'd1;
                        if (s_wlast) begin
                            w_line_idx  <= 3'd0;
                            w_cmd_done  <= 1'b0;
                            w_data_done <= 1'b0;
                            state       <= ST_WR_CMD;
                        end
                    end
                end

                ST_WR_CMD: begin
                    if (ddr_cmd_ready && !w_cmd_done)
                        w_cmd_done <= 1'b1;
                    if (ddr_wr_data_rdy && !w_data_done)
                        w_data_done <= 1'b1;
                    if ((w_cmd_done || ddr_cmd_ready) && (w_data_done || ddr_wr_data_rdy)) begin
                        w_cmd_done  <= 1'b0;
                        w_data_done <= 1'b0;
                        if (w_line_idx + 3'd1 == w_nlines) begin
                            w_line_idx <= 3'd0;
                            state      <= ST_B_RESP;
                        end else begin
                            w_line_idx <= w_line_idx + 3'd1;
                        end
                    end
                end

                ST_B_RESP: begin
                    if (s_bready)
                        state <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end
endmodule
