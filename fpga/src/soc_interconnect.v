// Simple AXI3 interconnect for one OpenLA132 master:
//   0x0000_0000 - 0x0FFF_FFFF : DDR3 (via axi_ddr3_bridge)
//   0x1C00_0000 - 0x1C00_1FFF : BootROM (8KB BRAM)
//   0x1FE0_0000 - 0x1FE0_0FFF : 16550A UART
//   0x1FE0_1000 - 0x1FE0_1FFF : microSD SPI master
module soc_interconnect(
    input  wire        clk,
    input  wire        rst,

    // Master (CPU) AXI3 slave port
    input  wire [3:0]  m_arid,
    input  wire [31:0] m_araddr,
    input  wire [3:0]  m_arlen,
    input  wire [2:0]  m_arsize,
    input  wire [1:0]  m_arburst,
    input  wire [1:0]  m_arlock,
    input  wire [3:0]  m_arcache,
    input  wire [2:0]  m_arprot,
    input  wire        m_arvalid,
    output wire        m_arready,
    output wire [3:0]  m_rid,
    output wire [31:0] m_rdata,
    output wire [1:0]  m_rresp,
    output wire        m_rlast,
    output wire        m_rvalid,
    input  wire        m_rready,
    input  wire [3:0]  m_awid,
    input  wire [31:0] m_awaddr,
    input  wire [3:0]  m_awlen,
    input  wire [2:0]  m_awsize,
    input  wire [1:0]  m_awburst,
    input  wire [1:0]  m_awlock,
    input  wire [3:0]  m_awcache,
    input  wire [2:0]  m_awprot,
    input  wire        m_awvalid,
    output wire        m_awready,
    input  wire [3:0]  m_wid,
    input  wire [31:0] m_wdata,
    input  wire [3:0]  m_wstrb,
    input  wire        m_wlast,
    input  wire        m_wvalid,
    output wire        m_wready,
    output wire [3:0]  m_bid,
    output wire [1:0]  m_bresp,
    output wire        m_bvalid,
    input  wire        m_bready,

    // DDR3 bridge AXI slave
    output wire        br_arvalid,
    input  wire        br_arready,
    output wire [3:0]  br_arid,
    output wire [31:0] br_araddr,
    output wire [3:0]  br_arlen,
    output wire [2:0]  br_arsize,
    input  wire        br_rvalid,
    output wire        br_rready,
    input  wire [3:0]  br_rid,
    input  wire [31:0] br_rdata,
    input  wire [1:0]  br_rresp,
    input  wire        br_rlast,
    output wire        br_awvalid,
    input  wire        br_awready,
    output wire [3:0]  br_awid,
    output wire [31:0] br_awaddr,
    output wire [3:0]  br_awlen,
    output wire [2:0]  br_awsize,
    output wire        br_wvalid,
    input  wire        br_wready,
    output wire [3:0]  br_wid,
    output wire [31:0] br_wdata,
    output wire [3:0]  br_wstrb,
    output wire        br_wlast,
    input  wire        br_bvalid,
    output wire        br_bready,
    input  wire [3:0]  br_bid,
    input  wire [1:0]  br_bresp,

    // BootROM
    output wire        boot_ce,
    output wire [10:0] boot_addr,
    input  wire [31:0] boot_rdata,

    // UART simple bus
    output wire        uart_req,
    output wire        uart_we,
    output wire [2:0]  uart_addr,
    output wire [31:0] uart_wdata,
    output wire [3:0]  uart_wstrb,
    input  wire [31:0] uart_rdata,

    // microSD SPI master simple bus
    output wire        sd_req,
    output wire        sd_we,
    output wire [2:0]  sd_addr,
    output wire [31:0] sd_wdata,
    output wire [3:0]  sd_wstrb,
    input  wire [31:0] sd_rdata
);
    // ---------------- decode ----------------
    wire ar_ddr  = (m_araddr[31:28] == 4'h0);
    wire ar_boot = (m_araddr[31:13] == 19'hE000);
    wire ar_uart = (m_araddr[31:12] == 20'h1FE00);
    wire ar_sd   = (m_araddr[31:12] == 20'h1FE01);

    wire aw_ddr  = (m_awaddr[31:28] == 4'h0);
    wire aw_boot = (m_awaddr[31:13] == 19'hE000);
    wire aw_uart = (m_awaddr[31:12] == 20'h1FE00);
    wire aw_sd   = (m_awaddr[31:12] == 20'h1FE01);

    // ---------------- read FSM ----------------
    localparam RD_IDLE     = 3'd0;
    localparam RD_DDR      = 3'd1;
    localparam RD_BOOT     = 3'd2;
    localparam RD_UART_REQ = 3'd3;
    localparam RD_UART_DAT = 3'd4;
    localparam RD_SD_REQ   = 3'd5;
    localparam RD_SD_DAT   = 3'd6;

    reg [2:0]  rd_st;
    reg [3:0]  rd_id;
    reg [2:0]  rd_uaddr;

    assign m_arready = (rd_st == RD_IDLE) &&
                       (ar_ddr ? br_arready : (ar_boot || ar_uart || ar_sd));

    assign br_arvalid = (rd_st == RD_IDLE) && m_arvalid && ar_ddr;
    assign br_arid    = m_arid;
    assign br_araddr  = m_araddr;
    assign br_arlen   = m_arlen;
    assign br_arsize  = m_arsize;

    assign boot_ce   = (rd_st == RD_IDLE) && m_arvalid && ar_boot;
    assign boot_addr = m_araddr[12:2];

    assign m_rvalid = (rd_st == RD_DDR)      ? br_rvalid :
                      (rd_st == RD_BOOT)     ? 1'b1 :
                      (rd_st == RD_UART_DAT) ? 1'b1 :
                      (rd_st == RD_SD_DAT)   ? 1'b1 : 1'b0;
    assign m_rid    = (rd_st == RD_DDR)  ? br_rid : rd_id;
    assign m_rdata  = (rd_st == RD_DDR)      ? br_rdata :
                      (rd_st == RD_BOOT)     ? boot_rdata :
                      (rd_st == RD_UART_DAT) ? uart_rdata :
                      (rd_st == RD_SD_DAT)   ? sd_rdata : 32'd0;
    assign m_rresp  = (rd_st == RD_DDR) ? br_rresp : 2'b00;
    assign m_rlast  = (rd_st == RD_DDR) ? br_rlast : 1'b1;
    assign br_rready = (rd_st == RD_DDR) && m_rready;

    // ---------------- write FSM ----------------
    localparam WR_IDLE        = 3'd0;
    localparam WR_DDR_W       = 3'd1;
    localparam WR_DDR_B       = 3'd2;
    localparam WR_SIMPLE_W    = 3'd3;
    localparam WR_SIMPLE_REQ  = 3'd4;
    localparam WR_SIMPLE_RESP = 3'd5;

    reg [2:0]  wr_st;
    reg [3:0]  wr_id;
    reg [2:0]  wr_uaddr;
    reg        wr_is_uart;
    reg        wr_is_sd;
    reg [31:0] wr_wdata;
    reg [3:0]  wr_wstrb;

    assign m_awready = (wr_st == WR_IDLE) &&
                       (aw_ddr ? br_awready : (aw_boot || aw_uart || aw_sd));

    assign br_awvalid = (wr_st == WR_IDLE) && m_awvalid && aw_ddr;
    assign br_awid    = m_awid;
    assign br_awaddr  = m_awaddr;
    assign br_awlen   = m_awlen;
    assign br_awsize  = m_awsize;

    assign m_wready   = (wr_st == WR_DDR_W) ? br_wready :
                        (wr_st == WR_SIMPLE_W) ? 1'b1 : 1'b0;
    assign br_wvalid  = (wr_st == WR_DDR_W) && m_wvalid;
    assign br_wid     = m_wid;
    assign br_wdata   = m_wdata;
    assign br_wstrb   = m_wstrb;
    assign br_wlast   = m_wlast;

    assign m_bvalid = (wr_st == WR_DDR_B) ? br_bvalid :
                      (wr_st == WR_SIMPLE_RESP) ? 1'b1 : 1'b0;
    assign m_bid    = (wr_st == WR_DDR_B) ? br_bid : wr_id;
    assign m_bresp  = (wr_st == WR_DDR_B) ? br_bresp : 2'b00;
    assign br_bready = (wr_st == WR_DDR_B) && m_bready;

    // UART bus arbitration
    wire uart_rd_req = (rd_st == RD_UART_REQ);
    wire uart_wr_req = (wr_st == WR_SIMPLE_REQ) && wr_is_uart && !uart_rd_req;

    assign uart_req   = uart_rd_req || uart_wr_req;
    assign uart_we    = uart_wr_req;
    assign uart_addr  = uart_rd_req ? rd_uaddr : wr_uaddr;
    assign uart_wdata = wr_wdata;
    assign uart_wstrb = wr_wstrb;

    // microSD SPI master bus arbitration
    wire sd_rd_req = (rd_st == RD_SD_REQ);
    wire sd_wr_req = (wr_st == WR_SIMPLE_REQ) && wr_is_sd && !sd_rd_req;

    assign sd_req   = sd_rd_req || sd_wr_req;
    assign sd_we    = sd_wr_req;
    assign sd_addr  = sd_rd_req ? rd_uaddr : wr_uaddr;
    assign sd_wdata = wr_wdata;
    assign sd_wstrb = wr_wstrb;

    always @(posedge clk) begin
        if (rst) begin
            rd_st    <= RD_IDLE;
            rd_id    <= 4'd0;
            rd_uaddr <= 3'd0;
            wr_st    <= WR_IDLE;
            wr_id    <= 4'd0;
            wr_uaddr <= 3'd0;
            wr_is_uart <= 1'b0;
            wr_is_sd   <= 1'b0;
            wr_wdata <= 32'd0;
            wr_wstrb <= 4'd0;
        end else begin
            // ----- read FSM -----
            case (rd_st)
                RD_IDLE: begin
                    if (m_arvalid && m_arready) begin
                        if (ar_ddr) begin
                            rd_st <= RD_DDR;
                        end else if (ar_boot) begin
                            rd_id <= m_arid;
                            rd_st <= RD_BOOT;
                        end else if (ar_uart) begin
                            rd_id    <= m_arid;
                            rd_uaddr <= m_araddr[4:2];
                            rd_st    <= RD_UART_REQ;
                        end else if (ar_sd) begin
                            rd_id    <= m_arid;
                            rd_uaddr <= m_araddr[4:2];
                            rd_st    <= RD_SD_REQ;
                        end
                    end
                end
                RD_DDR: begin
                    if (br_rvalid && m_rready && br_rlast)
                        rd_st <= RD_IDLE;
                end
                RD_BOOT: begin
                    if (m_rready)
                        rd_st <= RD_IDLE;
                end
                RD_UART_REQ: begin
                    rd_st <= RD_UART_DAT;
                end
                RD_UART_DAT: begin
                    if (m_rready)
                        rd_st <= RD_IDLE;
                end
                RD_SD_REQ: begin
                    rd_st <= RD_SD_DAT;
                end
                RD_SD_DAT: begin
                    if (m_rready)
                        rd_st <= RD_IDLE;
                end
                default: rd_st <= RD_IDLE;
            endcase

            // ----- write FSM -----
            case (wr_st)
                WR_IDLE: begin
                    if (m_awvalid && m_awready) begin
                        if (aw_ddr) begin
                            wr_st <= WR_DDR_W;
                        end else begin
                            wr_id      <= m_awid;
                            wr_uaddr   <= m_awaddr[4:2];
                            wr_is_uart <= aw_uart;
                            wr_is_sd   <= aw_sd;
                            wr_st      <= WR_SIMPLE_W;
                        end
                    end
                end
                WR_DDR_W: begin
                    if (m_wvalid && br_wready && m_wlast)
                        wr_st <= WR_DDR_B;
                end
                WR_DDR_B: begin
                    if (br_bvalid && m_bready)
                        wr_st <= WR_IDLE;
                end
                WR_SIMPLE_W: begin
                    if (m_wvalid) begin
                        wr_wdata <= m_wdata;
                        wr_wstrb <= m_wstrb;
                        if (m_wlast)
                            wr_st <= WR_SIMPLE_REQ;
                    end
                end
                WR_SIMPLE_REQ: begin
                    if (wr_is_uart) begin
                        if (!uart_rd_req)
                            wr_st <= WR_SIMPLE_RESP;
                    end else if (wr_is_sd) begin
                        if (!sd_rd_req)
                            wr_st <= WR_SIMPLE_RESP;
                    end else begin
                        wr_st <= WR_SIMPLE_RESP;
                    end
                end
                WR_SIMPLE_RESP: begin
                    if (m_bready)
                        wr_st <= WR_IDLE;
                end
                default: wr_st <= WR_IDLE;
            endcase
        end
    end
endmodule
