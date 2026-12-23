// NS16550A compatible UART with simple synchronous bus interface.
// Address: bus_addr selects 16550 register 0..7 (access stride 4 bytes).
// Also emits a pulse each time a byte starts transmitting on TX so the
// HDMI text terminal mirrors exactly what is sent on the serial line.
module uart_16550_bus #(
    parameter integer CLK_FREQ   = 50_000_000,
    parameter integer BAUD_RATE  = 115200,
    parameter integer FIFO_DEPTH = 16
)(
    input  wire        clk,
    input  wire        rst,

    input  wire        bus_req,
    input  wire        bus_we,
    input  wire [2:0]  bus_addr,
    input  wire [31:0] bus_wdata,
    input  wire [3:0]  bus_wstrb,
    output reg  [31:0] bus_rdata,

    output reg         tx_o,
    input  wire        rx_i,
    output wire        irq_o,

    output reg         tx_start_valid,
    output reg  [7:0]  tx_start_data
);
    localparam integer DEFAULT_DIV = (CLK_FREQ / (16 * BAUD_RATE)) < 1 ? 1 : (CLK_FREQ / (16 * BAUD_RATE));

    reg [7:0]  ier, lcr, mcr, scr, dll, dlm;
    reg        fcr_fifo_en;

    wire       dlab    = lcr[7];
    wire [15:0] divisor = (({dlm, dll} == 16'd0) ? 16'd1 : {dlm, dll});

    // 16x baud tick
    reg [15:0] baud_cnt;
    wire       tick_16x = (baud_cnt == 16'd0);

    always @(posedge clk) begin
        if (rst) begin
            baud_cnt <= DEFAULT_DIV[15:0] - 16'd1;
        end else if (baud_cnt == 16'd0) begin
            baud_cnt <= divisor - 16'd1;
        end else begin
            baud_cnt <= baud_cnt - 16'd1;
        end
    end

    // TX FIFO
    reg [7:0] tx_fifo [0:FIFO_DEPTH-1];
    reg [4:0] tx_wr_ptr, tx_rd_ptr;
    wire [4:0] tx_count = tx_wr_ptr - tx_rd_ptr;
    wire       tx_empty = (tx_count == 5'd0);
    wire       tx_full  = (tx_count == FIFO_DEPTH[4:0]);

    // RX FIFO
    reg [7:0] rx_fifo [0:FIFO_DEPTH-1];
    reg [4:0] rx_wr_ptr, rx_rd_ptr;
    wire [4:0] rx_count = rx_wr_ptr - rx_rd_ptr;
    wire       rx_empty = (rx_count == 5'd0);
    wire       rx_full  = (rx_count == FIFO_DEPTH[4:0]);

    // TX engine
    reg        tx_busy;
    reg [3:0]  tx_sub_cnt;
    reg [3:0]  tx_bit_cnt;
    reg [9:0]  tx_shift;
    reg        tx_pop;

    always @(posedge clk) begin
        if (rst) begin
            tx_busy        <= 1'b0;
            tx_sub_cnt     <= 4'd0;
            tx_bit_cnt     <= 4'd0;
            tx_shift       <= 10'h3FF;
            tx_o           <= 1'b1;
            tx_pop         <= 1'b0;
            tx_start_valid <= 1'b0;
            tx_start_data  <= 8'd0;
        end else begin
            tx_pop         <= 1'b0;
            tx_start_valid <= 1'b0;
            if (!tx_busy) begin
                tx_o <= 1'b1;
                if (!tx_empty) begin
                    tx_shift       <= {1'b1, tx_fifo[tx_rd_ptr[3:0]], 1'b0};
                    tx_start_data  <= tx_fifo[tx_rd_ptr[3:0]];
                    tx_start_valid <= 1'b1;
                    tx_busy        <= 1'b1;
                    tx_sub_cnt     <= 4'd15;
                    tx_bit_cnt     <= 4'd9;
                    tx_o           <= 1'b0;
                    tx_pop         <= 1'b1;
                end
            end else if (tick_16x) begin
                if (tx_sub_cnt == 4'd0) begin
                    if (tx_bit_cnt == 4'd0) begin
                        tx_busy <= 1'b0;
                        tx_o    <= 1'b1;
                    end else begin
                        tx_shift   <= {1'b1, tx_shift[9:1]};
                        tx_o       <= tx_shift[1];
                        tx_bit_cnt <= tx_bit_cnt - 4'd1;
                        tx_sub_cnt <= 4'd15;
                    end
                end else begin
                    tx_sub_cnt <= tx_sub_cnt - 4'd1;
                end
            end
        end
    end

    // RX engine (2FF sync + 16x oversampling)
    reg [1:0]  rx_sync;
    wire       rx_in = rx_sync[1];
    reg        rx_busy;
    reg [3:0]  rx_sub_cnt;
    reg [3:0]  rx_bit_cnt;
    reg [7:0]  rx_shift;
    reg        rx_push;
    reg [7:0]  rx_push_data;

    always @(posedge clk) begin
        if (rst) begin
            rx_sync      <= 2'b11;
            rx_busy      <= 1'b0;
            rx_sub_cnt   <= 4'd0;
            rx_bit_cnt   <= 4'd0;
            rx_shift     <= 8'd0;
            rx_push      <= 1'b0;
            rx_push_data <= 8'd0;
        end else begin
            rx_sync <= {rx_sync[0], rx_i};
            rx_push <= 1'b0;
            if (!rx_busy) begin
                if (rx_in == 1'b0) begin
                    rx_busy    <= 1'b1;
                    rx_sub_cnt <= 4'd7;
                    rx_bit_cnt <= 4'd0;
                end
            end else if (tick_16x) begin
                if (rx_sub_cnt == 4'd0) begin
                    if (rx_bit_cnt == 4'd0) begin
                        if (rx_in == 1'b0) begin
                            rx_bit_cnt <= 4'd1;
                            rx_sub_cnt <= 4'd15;
                        end else begin
                            rx_busy <= 1'b0;
                        end
                    end else if (rx_bit_cnt <= 4'd8) begin
                        rx_shift   <= {rx_in, rx_shift[7:1]};
                        rx_bit_cnt <= rx_bit_cnt + 4'd1;
                        rx_sub_cnt <= 4'd15;
                    end else begin
                        rx_busy <= 1'b0;
                        if (rx_in == 1'b1) begin
                            rx_push      <= 1'b1;
                            rx_push_data <= rx_shift;
                        end
                    end
                end else begin
                    rx_sub_cnt <= rx_sub_cnt - 4'd1;
                end
            end
        end
    end

    // Interrupts
    wire irq_rx = ier[0] && !rx_empty;
    wire irq_tx = ier[1] && tx_empty;
    assign irq_o = irq_rx || irq_tx;

    wire [7:0] iir_val = irq_rx ? {fcr_fifo_en, fcr_fifo_en, 6'b00_0100} :
                         irq_tx ? {fcr_fifo_en, fcr_fifo_en, 6'b00_0010} :
                                  {fcr_fifo_en, fcr_fifo_en, 6'b00_0001};

    wire [7:0] lsr_val = {1'b0, (tx_empty && !tx_busy), tx_empty, 4'b0000, !rx_empty};

    reg [31:0] rd_mux;
    always @(*) begin
        case (bus_addr)
            3'd0: rd_mux = {24'd0, dlab ? dll : (rx_empty ? 8'd0 : rx_fifo[rx_rd_ptr[3:0]])};
            3'd1: rd_mux = {24'd0, dlab ? dlm : ier};
            3'd2: rd_mux = {24'd0, iir_val};
            3'd3: rd_mux = {24'd0, lcr};
            3'd4: rd_mux = {24'd0, mcr};
            3'd5: rd_mux = {24'd0, lsr_val};
            3'd6: rd_mux = 32'h0000_00B0;
            3'd7: rd_mux = {24'd0, scr};
            default: rd_mux = 32'd0;
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            ier         <= 8'h00;
            lcr         <= 8'h03;
            mcr         <= 8'h00;
            scr         <= 8'h00;
            dll         <= DEFAULT_DIV[7:0];
            dlm         <= DEFAULT_DIV[15:8];
            fcr_fifo_en <= 1'b1;
            tx_wr_ptr   <= 5'd0;
            tx_rd_ptr   <= 5'd0;
            rx_wr_ptr   <= 5'd0;
            rx_rd_ptr   <= 5'd0;
            bus_rdata   <= 32'd0;
        end else begin
            if (tx_pop)
                tx_rd_ptr <= tx_rd_ptr + 5'd1;
            if (rx_push && !rx_full) begin
                rx_fifo[rx_wr_ptr[3:0]] <= rx_push_data;
                rx_wr_ptr               <= rx_wr_ptr + 5'd1;
            end
            if (bus_req) begin
                if (bus_we) begin
                    if (bus_wstrb[0]) begin
                        case (bus_addr)
                            3'd0: begin
                                if (dlab) dll <= bus_wdata[7:0];
                                else if (!tx_full) begin
                                    tx_fifo[tx_wr_ptr[3:0]] <= bus_wdata[7:0];
                                    tx_wr_ptr <= tx_wr_ptr + 5'd1;
                                end
                            end
                            3'd1: begin
                                if (dlab) dlm <= bus_wdata[7:0];
                                else      ier <= bus_wdata[7:0];
                            end
                            3'd2: begin
                                fcr_fifo_en <= bus_wdata[0];
                                if (bus_wdata[1]) begin
                                    rx_wr_ptr <= 5'd0;
                                    rx_rd_ptr <= 5'd0;
                                end
                                if (bus_wdata[2]) begin
                                    tx_wr_ptr <= 5'd0;
                                    tx_rd_ptr <= 5'd0;
                                end
                            end
                            3'd3: lcr <= bus_wdata[7:0];
                            3'd4: mcr <= bus_wdata[7:0];
                            3'd7: scr <= bus_wdata[7:0];
                            default: ;
                        endcase
                    end
                end else begin
                    bus_rdata <= rd_mux;
                    if (bus_addr == 3'd0 && !dlab && !rx_empty)
                        rx_rd_ptr <= rx_rd_ptr + 5'd1;
                end
            end
        end
    end
endmodule
