// 80x25 text terminal displaying UART TX bytes on 640x480@60 HDMI
// Text engine runs on clk_sys (50MHz), pixel pipeline on pclk (25MHz).
module hdmi_text_terminal(
    input  wire        clk_sys,
    input  wire        rst_sys,
    input  wire        char_valid,
    input  wire [7:0]  char_data,

    input  wire        pclk,
    input  wire        rst_pclk,
    output wire [23:0] rgb,
    output wire        hs,
    output wire        vs,
    output wire        de
);
    // ---------------- Text engine (clk_sys) ----------------
    localparam T_IDLE   = 2'd0;
    localparam T_DECODE = 2'd1;
    localparam T_SCROLL = 2'd2;
    localparam T_CLEAR  = 2'd3;

    reg [1:0]  tstate;
    reg [1:0]  esc_state;
    reg [7:0]  lat_c;
    reg [6:0]  col;
    reg [4:0]  row;
    reg [4:0]  row_off;
    reg [4:0]  clear_row;
    reg [6:0]  clear_cnt;

    wire [7:0]  tabcol = {1'b0, col} + 8'd8;

    // physical row / cell address for current write (using current row/col)
    wire [5:0]  wsum  = {1'b0, row} + {2'b0, row_off};
    wire [4:0]  wphys = (wsum >= 6'd25) ? (wsum - 6'd25) : wsum[4:0];
    wire [10:0] wcell = ({6'd0, wphys} << 6) + ({6'd0, wphys} << 4) + {4'd0, col};

    // clear address for scrolling
    wire [10:0] ccell = ({6'd0, clear_row} << 6) + ({6'd0, clear_row} << 4) + {4'd0, clear_cnt};

    reg        ram_we;
    reg [10:0] ram_waddr;
    reg [7:0]  ram_wdata;

    always @(*) begin
        ram_we    = 1'b0;
        ram_waddr = 11'd0;
        ram_wdata = 8'h20;
        case (tstate)
            T_DECODE: begin
                if (lat_c >= 8'h20) begin
                    ram_we    = 1'b1;
                    ram_waddr = wcell;
                    ram_wdata = lat_c;
                end else if (lat_c == 8'h08 && col != 7'd0) begin
                    ram_we    = 1'b1;
                    ram_waddr = wcell - 11'd1;
                    ram_wdata = 8'h20;
                end
            end
            T_CLEAR: begin
                ram_we    = 1'b1;
                ram_waddr = ccell;
                ram_wdata = 8'h20;
            end
            default: ;
        endcase
    end

    always @(posedge clk_sys) begin
        if (rst_sys) begin
            tstate    <= T_IDLE;
            esc_state <= 2'd0;
            lat_c     <= 8'd0;
            col       <= 7'd0;
            row       <= 5'd0;
            row_off   <= 5'd0;
            clear_row <= 5'd0;
            clear_cnt <= 7'd0;
        end else begin
            case (tstate)
                T_IDLE: begin
                    if (char_valid) begin
                        if (esc_state == 2'd0) begin
                            if (char_data == 8'h1B) begin
                                esc_state <= 2'd1;
                            end else begin
                                lat_c  <= char_data;
                                tstate <= T_DECODE;
                            end
                        end else if (esc_state == 2'd1) begin
                            if (char_data == 8'h5B)
                                esc_state <= 2'd2;      // '['
                            else if (char_data == 8'h1B)
                                esc_state <= 2'd1;
                            else
                                esc_state <= 2'd0;
                        end else begin
                            // CSI: wait for final byte 0x40..0x7E
                            if (char_data >= 8'h40 && char_data <= 8'h7E)
                                esc_state <= 2'd0;
                        end
                    end
                end

                T_DECODE: begin
                    tstate <= T_IDLE;
                    if (lat_c == 8'h0D) begin            // CR
                        col <= 7'd0;
                    end else if (lat_c == 8'h0A) begin   // LF
                        if (row == 5'd24)
                            tstate <= T_SCROLL;
                        else
                            row <= row + 5'd1;
                    end else if (lat_c == 8'h08) begin   // BS
                        if (col != 7'd0)
                            col <= col - 7'd1;
                    end else if (lat_c == 8'h09) begin   // TAB
                        if (tabcol < 8'd80)
                            col <= tabcol[6:0];
                        else
                            col <= 7'd0;
                    end else if (lat_c >= 8'h20) begin   // printable
                        if (col == 7'd79) begin
                            col <= 7'd0;
                            if (row == 5'd24)
                                tstate <= T_SCROLL;
                            else
                                row <= row + 5'd1;
                        end else begin
                            col <= col + 7'd1;
                        end
                    end
                end

                T_SCROLL: begin
                    row_off   <= (row_off == 5'd24) ? 5'd0 : (row_off + 5'd1);
                    clear_row <= row_off;
                    clear_cnt <= 7'd0;
                    tstate    <= T_CLEAR;
                end

                T_CLEAR: begin
                    if (clear_cnt == 7'd79) begin
                        tstate <= T_IDLE;
                    end else begin
                        clear_cnt <= clear_cnt + 7'd1;
                    end
                end

                default: tstate <= T_IDLE;
            endcase
        end
    end

    // ---------------- Pixel pipeline (pclk) ----------------
    localparam H_SYNC=96, H_BP=48, H_ACT=640, H_FP=16, H_TOTAL=800;
    localparam V_SYNC=2,  V_BP=33, V_ACT=480, V_FP=10, V_TOTAL=525;

    reg [9:0] hcnt, vcnt;
    always @(posedge pclk) begin
        if (!rst_pclk) begin
            hcnt <= 10'd0;
            vcnt <= 10'd0;
        end else if (hcnt == H_TOTAL-1) begin
            hcnt <= 10'd0;
            if (vcnt == V_TOTAL-1)
                vcnt <= 10'd0;
            else
                vcnt <= vcnt + 10'd1;
        end else begin
            hcnt <= hcnt + 10'd1;
        end
    end

    wire hs_w = ~(hcnt < H_SYNC);
    wire vs_w = ~(vcnt < V_SYNC);
    wire h_act = (hcnt >= H_SYNC+H_BP) && (hcnt < H_SYNC+H_BP+H_ACT);
    wire v_act = (vcnt >= V_SYNC+V_BP) && (vcnt < V_SYNC+V_BP+V_ACT);
    wire de_w  = h_act && v_act;
    wire [9:0] x0 = hcnt - (H_SYNC+H_BP);
    wire [9:0] y0 = vcnt - (V_SYNC+V_BP);

    // Synchronize terminal state into pclk domain
    reg [4:0] row_off_s1, row_off_s2;
    reg [6:0] cur_col_s1, cur_col_s2;
    reg [4:0] cur_row_s1, cur_row_s2;
    always @(posedge pclk) begin
        row_off_s1 <= row_off;  row_off_s2 <= row_off_s1;
        cur_col_s1 <= col;      cur_col_s2 <= cur_col_s1;
        cur_row_s1 <= row;      cur_row_s2 <= cur_row_s1;
    end

    wire in_text0 = de_w && (y0 >= 10'd40) && (y0 < 10'd440);
    wire [9:0] text_y = y0 - 10'd40;
    wire [6:0] tx = x0[9:3];
    wire [4:0] ty = text_y[8:4];
    wire [3:0] frow = text_y[3:0];

    wire [5:0] rsum  = {1'b0, ty} + {1'b0, row_off_s2};
    wire [4:0] rphys = (rsum >= 6'd25) ? (rsum - 6'd25) : rsum[4:0];
    wire [10:0] raddr = in_text0
                        ? (({6'd0, rphys} << 6) + ({6'd0, rphys} << 4) + {4'd0, tx})
                        : 11'd0;

    wire [7:0] char_q;
    char_ram u_char_ram(
        .clka  (clk_sys),
        .wea   (ram_we),
        .addra (ram_waddr),
        .dina  (ram_wdata),
        .clkb  (pclk),
        .addrb (raddr),
        .doutb (char_q)
    );

    // Pipeline stage 1
    reg [3:0] frow_d1;
    reg [2:0] xbit_d1;
    reg [4:0] ty_d1;
    reg [6:0] tx_d1;
    reg intext_d1, de_d1, hs_d1, vs_d1;

    always @(posedge pclk) begin
        frow_d1   <= frow;
        xbit_d1   <= x0[2:0];
        ty_d1     <= ty;
        tx_d1     <= tx;
        intext_d1 <= in_text0;
        de_d1     <= de_w;
        hs_d1     <= hs_w;
        vs_d1     <= vs_w;
    end

    // Font ROM (synchronous read -> stage 2)
    wire [7:0] font_q;
    font_rom u_font_rom(
        .clk  (pclk),
        .addr ({char_q, frow_d1}),
        .dout (font_q)
    );

    reg [2:0] xbit_d2;
    reg intext_d2, de_d2, hs_d2, vs_d2;
    reg curs_d1, curs_d2;

    wire curs_hit0 = in_text0 && (ty == cur_row_s2) && (tx == cur_col_s2) &&
                     (x0[2:0] <= 3'd5) && (frow >= 4'd14);

    always @(posedge pclk) begin
        xbit_d2   <= xbit_d1;
        intext_d2 <= intext_d1;
        de_d2     <= de_d1;
        hs_d2     <= hs_d1;
        vs_d2     <= vs_d1;
        curs_d1   <= curs_hit0;
        curs_d2   <= curs_d1;
    end

    reg [23:0] blink_cnt;
    always @(posedge pclk) begin
        if (!rst_pclk)
            blink_cnt <= 24'd0;
        else
            blink_cnt <= blink_cnt + 24'd1;
    end
    wire blink_on = blink_cnt[22];

    wire [7:0] fbit = font_q >> (3'd7 - xbit_d2);
    wire pix_on = intext_d2 && (fbit[0] || (curs_d2 && blink_on));

    wire [23:0] fg = 24'h40FF70;
    wire [23:0] bg = 24'h000000;
    assign rgb = de_d2 ? (pix_on ? fg : bg) : 24'h000000;
    assign hs  = hs_d2;
    assign vs  = vs_d2;
    assign de  = de_d2;
endmodule
