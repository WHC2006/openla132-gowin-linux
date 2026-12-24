// Minimal memory-mapped SPI master for the ACG720 microSD socket.
// The SD card is driven in SPI mode (CLK/CMD(MOSI)/DAT0(MISO)/DAT3(CS));
// BootROM implements the SD command protocol and reads/writes raw blocks.
//
// Register map (word offsets, 0x1FE01000 base):
//   0: CTRL   bit0 = CS_N (0 = selected, 1 = deselected), default 1
//   1: DIV    SCLK = clk / (2 * (DIV + 1)); DIV=29 -> 400kHz, DIV=1 -> 6MHz
//   2: TXDATA write byte to shift out (starts an 8-bit SPI transfer)
//   3: RXDATA last received byte
//   4: STATUS bit0 = busy
module sd_spi_master(
    input  wire        clk,
    input  wire        rst,

    input  wire        bus_req,
    input  wire        bus_we,
    input  wire [2:0]  bus_addr,
    input  wire [31:0] bus_wdata,
    input  wire [3:0]  bus_wstrb,
    output reg  [31:0] bus_rdata,

    output reg         sd_clk,
    output reg         sd_mosi,
    input  wire        sd_miso,
    output wire        sd_cs_n
);
    reg        cs_n;
    reg [15:0] div_reg;
    reg        busy;
    reg [15:0] div_cnt;
    reg [3:0]  bit_cnt;
    reg [7:0]  tx_shift;
    reg [7:0]  rx_shift;

    assign sd_cs_n = cs_n;

    always @(posedge clk) begin
        if (rst) begin
            cs_n      <= 1'b1;
            div_reg   <= 16'd29;
            busy      <= 1'b0;
            div_cnt   <= 16'd0;
            bit_cnt   <= 4'd0;
            tx_shift  <= 8'hFF;
            rx_shift  <= 8'hFF;
            sd_clk    <= 1'b0;
            sd_mosi   <= 1'b1;
            bus_rdata <= 32'd0;
        end else begin
            if (bus_req) begin
                if (bus_we) begin
                    case (bus_addr)
                        3'd0: if (bus_wstrb[0]) cs_n <= bus_wdata[0];
                        3'd1: begin
                            if (bus_wstrb[0]) div_reg[7:0]  <= bus_wdata[7:0];
                            if (bus_wstrb[1]) div_reg[15:8] <= bus_wdata[15:8];
                        end
                        3'd2: if (bus_wstrb[0] && !busy) begin
                            tx_shift <= bus_wdata[7:0];
                            sd_mosi  <= bus_wdata[7];
                            rx_shift <= 8'h00;
                            busy     <= 1'b1;
                            bit_cnt  <= 4'd0;
                            div_cnt  <= div_reg;
                            sd_clk   <= 1'b0;
                        end
                        default: ;
                    endcase
                end else begin
                    case (bus_addr)
                        3'd0: bus_rdata <= {31'd0, cs_n};
                        3'd1: bus_rdata <= {16'd0, div_reg};
                        3'd3: bus_rdata <= {24'd0, rx_shift};
                        3'd4: bus_rdata <= {31'd0, busy};
                        default: bus_rdata <= 32'd0;
                    endcase
                end
            end

            if (busy) begin
                if (div_cnt == 16'd0) begin
                    if (!sd_clk) begin
                        // Rising edge: sample MISO (SPI mode 0).
                        sd_clk   <= 1'b1;
                        rx_shift <= {rx_shift[6:0], sd_miso};
                        div_cnt  <= div_reg;
                    end else begin
                        // Falling edge: shift next MOSI bit.
                        sd_clk <= 1'b0;
                        if (bit_cnt == 4'd7) begin
                            busy    <= 1'b0;
                            sd_mosi <= 1'b1;
                        end else begin
                            bit_cnt  <= bit_cnt + 4'd1;
                            sd_mosi  <= tx_shift[6];
                            tx_shift <= {tx_shift[6:0], 1'b1};
                            div_cnt  <= div_reg;
                        end
                    end
                end else begin
                    div_cnt <= div_cnt - 16'd1;
                end
            end
        end
    end
endmodule
