// AXI3 clock-domain-crossing bridge using asynchronous FIFOs.
// Slow side (s_*, clk_s) connects to the CPU-side interconnect.
// Fast side (m_*, clk_f) connects to the DDR3 AXI bridge.
module axi_cdc_bridge(
    // Slow domain AXI3 slave interface
    input  wire        clk_s,
    input  wire        rst_s,
    input  wire [3:0]  s_arid,
    input  wire [31:0] s_araddr,
    input  wire [3:0]  s_arlen,
    input  wire [2:0]  s_arsize,
    input  wire        s_arvalid,
    output wire        s_arready,

    output wire [3:0]  s_rid,
    output wire [31:0] s_rdata,
    output wire [1:0]  s_rresp,
    output wire        s_rlast,
    output wire        s_rvalid,
    input  wire        s_rready,

    input  wire [3:0]  s_awid,
    input  wire [31:0] s_awaddr,
    input  wire [3:0]  s_awlen,
    input  wire [2:0]  s_awsize,
    input  wire        s_awvalid,
    output wire        s_awready,

    input  wire [3:0]  s_wid,
    input  wire [31:0] s_wdata,
    input  wire [3:0]  s_wstrb,
    input  wire        s_wlast,
    input  wire        s_wvalid,
    output wire        s_wready,

    output wire [3:0]  s_bid,
    output wire [1:0]  s_bresp,
    output wire        s_bvalid,
    input  wire        s_bready,

    // Fast domain AXI3 master interface
    input  wire        clk_f,
    input  wire        rst_f,
    output wire [3:0]  m_arid,
    output wire [31:0] m_araddr,
    output wire [3:0]  m_arlen,
    output wire [2:0]  m_arsize,
    output wire        m_arvalid,
    input  wire        m_arready,

    input  wire [3:0]  m_rid,
    input  wire [31:0] m_rdata,
    input  wire [1:0]  m_rresp,
    input  wire        m_rlast,
    input  wire        m_rvalid,
    output wire        m_rready,

    output wire [3:0]  m_awid,
    output wire [31:0] m_awaddr,
    output wire [3:0]  m_awlen,
    output wire [2:0]  m_awsize,
    output wire        m_awvalid,
    input  wire        m_awready,

    output wire [3:0]  m_wid,
    output wire [31:0] m_wdata,
    output wire [3:0]  m_wstrb,
    output wire        m_wlast,
    output wire        m_wvalid,
    input  wire        m_wready,

    input  wire [3:0]  m_bid,
    input  wire [1:0]  m_bresp,
    input  wire        m_bvalid,
    output wire        m_bready
);
    localparam integer FIFO_AW = 4;

    // AR: id(4) + addr(32) + len(4) + size(3) = 43 bits
    wire        ar_full, ar_empty;
    wire [42:0] ar_wdata = {s_arid, s_araddr, s_arlen, s_arsize};
    wire [42:0] ar_rdata;
    wire        ar_push = s_arvalid && s_arready;
    wire        ar_pop  = m_arvalid && m_arready;

    async_fifo #(.DW(43), .AW(FIFO_AW)) u_ar_fifo (
        .wclk(clk_s), .wrst(rst_s), .winc(ar_push), .wdata(ar_wdata), .wfull(ar_full),
        .rclk(clk_f), .rrst(rst_f), .rinc(ar_pop), .rdata(ar_rdata), .rempty(ar_empty)
    );
    assign s_arready        = !ar_full;
    assign m_arvalid        = !ar_empty;
    assign {m_arid, m_araddr, m_arlen, m_arsize} = ar_rdata;

    // R: id(4) + data(32) + resp(2) + last(1) = 39 bits
    wire        r_full, r_empty;
    wire [38:0] r_wdata = {m_rid, m_rdata, m_rresp, m_rlast};
    wire [38:0] r_rdata;
    wire        r_push = m_rvalid && m_rready;
    wire        r_pop  = s_rvalid && s_rready;

    async_fifo #(.DW(39), .AW(FIFO_AW)) u_r_fifo (
        .wclk(clk_f), .wrst(rst_f), .winc(r_push), .wdata(r_wdata), .wfull(r_full),
        .rclk(clk_s), .rrst(rst_s), .rinc(r_pop), .rdata(r_rdata), .rempty(r_empty)
    );
    assign m_rready              = !r_full;
    assign s_rvalid              = !r_empty;
    assign {s_rid, s_rdata, s_rresp, s_rlast} = r_rdata;

    // AW: id(4) + addr(32) + len(4) + size(3) = 43 bits
    wire        aw_full, aw_empty;
    wire [42:0] aw_wdata = {s_awid, s_awaddr, s_awlen, s_awsize};
    wire [42:0] aw_rdata;
    wire        aw_push = s_awvalid && s_awready;
    wire        aw_pop  = m_awvalid && m_awready;

    async_fifo #(.DW(43), .AW(FIFO_AW)) u_aw_fifo (
        .wclk(clk_s), .wrst(rst_s), .winc(aw_push), .wdata(aw_wdata), .wfull(aw_full),
        .rclk(clk_f), .rrst(rst_f), .rinc(aw_pop), .rdata(aw_rdata), .rempty(aw_empty)
    );
    assign s_awready        = !aw_full;
    assign m_awvalid        = !aw_empty;
    assign {m_awid, m_awaddr, m_awlen, m_awsize} = aw_rdata;

    // W: id(4) + data(32) + strb(4) + last(1) = 41 bits
    wire        w_full, w_empty;
    wire [40:0] w_wdata = {s_wid, s_wdata, s_wstrb, s_wlast};
    wire [40:0] w_rdata;
    wire        w_push = s_wvalid && s_wready;
    wire        w_pop  = m_wvalid && m_wready;

    async_fifo #(.DW(41), .AW(FIFO_AW)) u_w_fifo (
        .wclk(clk_s), .wrst(rst_s), .winc(w_push), .wdata(w_wdata), .wfull(w_full),
        .rclk(clk_f), .rrst(rst_f), .rinc(w_pop), .rdata(w_rdata), .rempty(w_empty)
    );
    assign s_wready  = !w_full;
    assign m_wvalid  = !w_empty;
    assign {m_wid, m_wdata, m_wstrb, m_wlast} = w_rdata;

    // B: id(4) + resp(2) = 6 bits
    wire       b_full, b_empty;
    wire [5:0] b_wdata = {m_bid, m_bresp};
    wire [5:0] b_rdata;
    wire       b_push = m_bvalid && m_bready;
    wire       b_pop  = s_bvalid && s_bready;

    async_fifo #(.DW(6), .AW(FIFO_AW)) u_b_fifo (
        .wclk(clk_f), .wrst(rst_f), .winc(b_push), .wdata(b_wdata), .wfull(b_full),
        .rclk(clk_s), .rrst(rst_s), .rinc(b_pop), .rdata(b_rdata), .rempty(b_empty)
    );
    assign m_bready         = !b_full;
    assign s_bvalid         = !b_empty;
    assign {s_bid, s_bresp} = b_rdata;
endmodule
