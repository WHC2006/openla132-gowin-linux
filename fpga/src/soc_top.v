// LA32 Linux SoC for CoreCourse ACG720 (GW5AT-138B)
// - OpenLA132 core (MMU + 16KB I/D caches)
// - 256MB DDR3 via Gowin native controller
// - 16550A UART at 0x1fe00000
// - BootROM at 0x1c000000 (8KB: SD card boot loader + UART flasher)
// - microSD card in SPI mode at 0x1fe01000
// - HDMI 640x480 text terminal mirroring UART TX
module soc_top(
    input  wire        clk50M,

    output wire        uart_tx,
    input  wire        uart_rx,

    // microSD socket (SPI mode: DAT3=CS, CMD=MOSI, DAT0=MISO, CLK=SCLK)
    output wire        sd_clk,
    output wire        sd_cmd,
    input  wire        sd_dat0,
    output wire        sd_dat1,
    output wire        sd_dat2,
    output wire        sd_dat3,

    // DDR3
    output wire [13:0] ddr_addr,
    output wire [2:0]  ddr_ba,
    output wire        ddr_cs_n,
    output wire        ddr_ras_n,
    output wire        ddr_cas_n,
    output wire        ddr_we_n,
    output wire        ddr_clk_p,
    output wire        ddr_clk_n,
    output wire        ddr_cke,
    output wire        ddr_odt,
    output wire        ddr_reset_n,
    output wire [1:0]  ddr_dm,
    inout  wire [15:0] ddr_dq,
    inout  wire [1:0]  ddr_dqs_p,
    inout  wire [1:0]  ddr_dqs_n,

    // HDMI
    output wire        hdmi1_clk_p,
    output wire        hdmi1_clk_n,
    output wire [2:0]  hdmi1_dat_p,
    output wire [2:0]  hdmi1_dat_n,
    output wire        hdmi1_oe,
    output wire        hdmi2_clk_p,
    output wire        hdmi2_clk_n,
    output wire [2:0]  hdmi2_dat_p,
    output wire [2:0]  hdmi2_dat_n,
    output wire        hdmi2_oe,

    output wire [1:0]  led
);
    // ===================== Clocks and reset =====================
    wire clk200, clk125, clk25, clk24, pll_lock;

    soc_pll u_pll(
        .clkin (clk50M),
        .reset (1'b0),
        .clk200(clk200),
        .clk125(clk125),
        .clk25 (clk25),
        .clk24 (clk24),
        .lock  (pll_lock)
    );

    reg [15:0] por_cnt;
    initial por_cnt = 16'd0;
    always @(posedge clk50M)
        if (!por_cnt[15]) por_cnt <= por_cnt + 16'd1;
    wire por_done = por_cnt[15];

    wire ddr_rst_n = por_done & pll_lock;
    wire soc_clk;
    wire ddr_rst;
    wire ddr_calib_done;

    // SoC reset: held while POR, PLL or DDR calibration is not ready.
    wire soc_arst = ~por_done | ~ddr_calib_done | ddr_rst;
    reg [2:0] soc_rst_sr;
    always @(posedge soc_clk or posedge soc_arst) begin
        if (soc_arst)
            soc_rst_sr <= 3'b111;
        else
            soc_rst_sr <= {soc_rst_sr[1:0], 1'b0};
    end
    wire soc_rst = soc_rst_sr[2];

    // Core clock (24MHz, meets CPU timing) and its synchronized reset.
    wire core_clk = clk24;
    reg [2:0] core_rst_sr;
    always @(posedge core_clk or posedge soc_arst) begin
        if (soc_arst)
            core_rst_sr <= 3'b111;
        else
            core_rst_sr <= {core_rst_sr[1:0], 1'b0};
    end
    wire core_rst = core_rst_sr[2];

    // ===================== DDR3 controller =====================
    wire [2:0]   ddr_cmd;
    wire         ddr_cmd_en;
    wire [27:0]  ddr_addr_w;
    wire         ddr_cmd_ready;
    wire [127:0] ddr_wr_data;
    wire         ddr_wr_data_en;
    wire         ddr_wr_data_end;
    wire [15:0]  ddr_wr_data_mask;
    wire         ddr_wr_data_rdy;
    wire [127:0] ddr_rd_data;
    wire         ddr_rd_data_valid;
    wire         ddr_rd_data_end;
    wire         ddr_pll_stop;
    wire         ddr_sr_ack, ddr_ref_ack;

    DDR3_IP u_ddr3(
        .clk                (clk50M),
        .pll_stop           (ddr_pll_stop),
        .memory_clk         (clk200),
        .pll_lock           (pll_lock),
        .rst_n              (ddr_rst_n),
        .clk_out            (soc_clk),
        .ddr_rst            (ddr_rst),
        .init_calib_complete(ddr_calib_done),
        .cmd_ready          (ddr_cmd_ready),
        .cmd                (ddr_cmd),
        .cmd_en             (ddr_cmd_en),
        .addr               (ddr_addr_w),
        .wr_data_rdy        (ddr_wr_data_rdy),
        .wr_data            (ddr_wr_data),
        .wr_data_en         (ddr_wr_data_en),
        .wr_data_end        (ddr_wr_data_end),
        .wr_data_mask       (ddr_wr_data_mask),
        .rd_data            (ddr_rd_data),
        .rd_data_valid      (ddr_rd_data_valid),
        .rd_data_end        (ddr_rd_data_end),
        .sr_req             (1'b0),
        .ref_req            (1'b0),
        .sr_ack             (ddr_sr_ack),
        .ref_ack            (ddr_ref_ack),
        .burst              (1'b1),
        .O_ddr_addr         (ddr_addr),
        .O_ddr_ba           (ddr_ba),
        .O_ddr_cs_n         (ddr_cs_n),
        .O_ddr_ras_n        (ddr_ras_n),
        .O_ddr_cas_n        (ddr_cas_n),
        .O_ddr_we_n         (ddr_we_n),
        .O_ddr_clk          (ddr_clk_p),
        .O_ddr_clk_n        (ddr_clk_n),
        .O_ddr_cke          (ddr_cke),
        .O_ddr_odt          (ddr_odt),
        .O_ddr_reset_n      (ddr_reset_n),
        .O_ddr_dqm          (ddr_dm),
        .IO_ddr_dq          (ddr_dq),
        .IO_ddr_dqs         (ddr_dqs_p),
        .IO_ddr_dqs_n       (ddr_dqs_n)
    );

    // ===================== CPU AXI wires =====================
    wire [3:0]  arid, arlen;
    wire [31:0] araddr;
    wire [2:0]  arsize, arprot;
    wire [1:0]  arburst, arlock;
    wire [3:0]  arcache;
    wire        arvalid, arready;
    wire [3:0]  rid;
    wire [31:0] rdata;
    wire [1:0]  rresp;
    wire        rlast, rvalid, rready;
    wire [3:0]  awid, awlen;
    wire [31:0] awaddr;
    wire [2:0]  awsize, awprot;
    wire [1:0]  awburst, awlock;
    wire [3:0]  awcache;
    wire        awvalid, awready;
    wire [3:0]  wid;
    wire [31:0] wdata;
    wire [3:0]  wstrb;
    wire        wlast, wvalid, wready;
    wire [3:0]  bid;
    wire [1:0]  bresp;
    wire        bvalid, bready;
    wire        cpu_sleeping;

    // ===================== Interconnect wires =====================
    wire        br_arvalid, br_arready;
    wire [3:0]  br_arid, br_arlen;
    wire [31:0] br_araddr;
    wire [2:0]  br_arsize;
    wire        br_rvalid, br_rready;
    wire [3:0]  br_rid;
    wire [31:0] br_rdata;
    wire [1:0]  br_rresp;
    wire        br_rlast;
    wire        br_awvalid, br_awready;
    wire [3:0]  br_awid, br_awlen;
    wire [31:0] br_awaddr;
    wire [2:0]  br_awsize;
    wire        br_wvalid, br_wready;
    wire [3:0]  br_wid;
    wire [31:0] br_wdata;
    wire [3:0]  br_wstrb;
    wire        br_wlast;
    wire        br_bvalid, br_bready;
    wire [3:0]  br_bid;
    wire [1:0]  br_bresp;

    // CDC bridge fast-side AXI3 signals (soc_clk domain)
    wire        bd_arvalid, bd_arready;
    wire [3:0]  bd_arid, bd_arlen;
    wire [31:0] bd_araddr;
    wire [2:0]  bd_arsize;
    wire        bd_rvalid, bd_rready;
    wire [3:0]  bd_rid;
    wire [31:0] bd_rdata;
    wire [1:0]  bd_rresp;
    wire        bd_rlast;
    wire        bd_awvalid, bd_awready;
    wire [3:0]  bd_awid, bd_awlen;
    wire [31:0] bd_awaddr;
    wire [2:0]  bd_awsize;
    wire        bd_wvalid, bd_wready;
    wire [3:0]  bd_wid;
    wire [31:0] bd_wdata;
    wire [3:0]  bd_wstrb;
    wire        bd_wlast;
    wire        bd_bvalid, bd_bready;
    wire [3:0]  bd_bid;
    wire [1:0]  bd_bresp;

    wire        boot_ce;
    wire [10:0] boot_addr;
    wire [31:0] boot_rdata;

    wire        uart_req, uart_we;
    wire [2:0]  uart_addr;
    wire [31:0] uart_wdata;
    wire [3:0]  uart_wstrb;
    wire [31:0] uart_rdata;
    wire        uart_irq;
    wire        uart_tx_start_valid;
    wire [7:0]  uart_tx_start_data;

    wire        sd_req, sd_we;
    wire [2:0]  sd_addr;
    wire [31:0] sd_wdata;
    wire [3:0]  sd_wstrb;
    wire [31:0] sd_rdata;
    wire        sd_cs_n;

    soc_interconnect u_ic(
        .clk        (core_clk),
        .rst        (core_rst),
        .m_arid     (arid),
        .m_araddr   (araddr),
        .m_arlen    (arlen),
        .m_arsize   (arsize),
        .m_arburst  (arburst),
        .m_arlock   (arlock),
        .m_arcache  (arcache),
        .m_arprot   (arprot),
        .m_arvalid  (arvalid),
        .m_arready  (arready),
        .m_rid      (rid),
        .m_rdata    (rdata),
        .m_rresp    (rresp),
        .m_rlast    (rlast),
        .m_rvalid   (rvalid),
        .m_rready   (rready),
        .m_awid     (awid),
        .m_awaddr   (awaddr),
        .m_awlen    (awlen),
        .m_awsize   (awsize),
        .m_awburst  (awburst),
        .m_awlock   (awlock),
        .m_awcache  (awcache),
        .m_awprot   (awprot),
        .m_awvalid  (awvalid),
        .m_awready  (awready),
        .m_wid      (wid),
        .m_wdata    (wdata),
        .m_wstrb    (wstrb),
        .m_wlast    (wlast),
        .m_wvalid   (wvalid),
        .m_wready   (wready),
        .m_bid      (bid),
        .m_bresp    (bresp),
        .m_bvalid   (bvalid),
        .m_bready   (bready),
        .br_arvalid (br_arvalid),
        .br_arready (br_arready),
        .br_arid    (br_arid),
        .br_araddr  (br_araddr),
        .br_arlen   (br_arlen),
        .br_arsize  (br_arsize),
        .br_rvalid  (br_rvalid),
        .br_rready  (br_rready),
        .br_rid     (br_rid),
        .br_rdata   (br_rdata),
        .br_rresp   (br_rresp),
        .br_rlast   (br_rlast),
        .br_awvalid (br_awvalid),
        .br_awready (br_awready),
        .br_awid    (br_awid),
        .br_awaddr  (br_awaddr),
        .br_awlen   (br_awlen),
        .br_awsize  (br_awsize),
        .br_wvalid  (br_wvalid),
        .br_wready  (br_wready),
        .br_wid     (br_wid),
        .br_wdata   (br_wdata),
        .br_wstrb   (br_wstrb),
        .br_wlast   (br_wlast),
        .br_bvalid  (br_bvalid),
        .br_bready  (br_bready),
        .br_bid     (br_bid),
        .br_bresp   (br_bresp),
        .boot_ce    (boot_ce),
        .boot_addr  (boot_addr),
        .boot_rdata (boot_rdata),
        .uart_req   (uart_req),
        .uart_we    (uart_we),
        .uart_addr  (uart_addr),
        .uart_wdata (uart_wdata),
        .uart_wstrb (uart_wstrb),
        .uart_rdata (uart_rdata),
        .sd_req     (sd_req),
        .sd_we      (sd_we),
        .sd_addr    (sd_addr),
        .sd_wdata   (sd_wdata),
        .sd_wstrb   (sd_wstrb),
        .sd_rdata   (sd_rdata)
    );

    bootrom u_bootrom(
        .clk  (core_clk),
        .ce   (boot_ce),
        .addr (boot_addr),
        .rdata(boot_rdata)
    );

    uart_16550_bus #(
        .CLK_FREQ  (24_000_000),
        .BAUD_RATE (115200)
    ) u_uart (
        .clk           (core_clk),
        .rst           (core_rst),
        .bus_req       (uart_req),
        .bus_we        (uart_we),
        .bus_addr      (uart_addr),
        .bus_wdata     (uart_wdata),
        .bus_wstrb     (uart_wstrb),
        .bus_rdata     (uart_rdata),
        .tx_o          (uart_tx),
        .rx_i          (uart_rx),
        .irq_o         (uart_irq),
        .tx_start_valid(uart_tx_start_valid),
        .tx_start_data (uart_tx_start_data)
    );

    // ===================== microSD SPI master =====================
    sd_spi_master u_sd_spi(
        .clk      (core_clk),
        .rst      (core_rst),
        .bus_req  (sd_req),
        .bus_we   (sd_we),
        .bus_addr (sd_addr),
        .bus_wdata(sd_wdata),
        .bus_wstrb(sd_wstrb),
        .bus_rdata(sd_rdata),
        .sd_clk   (sd_clk),
        .sd_mosi  (sd_cmd),
        .sd_miso  (sd_dat0),
        .sd_cs_n  (sd_cs_n)
    );
    assign sd_dat3 = sd_cs_n;
    assign sd_dat1 = 1'b1;
    assign sd_dat2 = 1'b1;

    // ===================== AXI CDC (24MHz core <-> 50MHz DDR) =====================
    axi_cdc_bridge u_cdc(
        .clk_s    (core_clk),
        .rst_s    (core_rst),
        .s_arid   (br_arid),
        .s_araddr (br_araddr),
        .s_arlen  (br_arlen),
        .s_arsize (br_arsize),
        .s_arvalid(br_arvalid),
        .s_arready(br_arready),
        .s_rid    (br_rid),
        .s_rdata  (br_rdata),
        .s_rresp  (br_rresp),
        .s_rlast  (br_rlast),
        .s_rvalid (br_rvalid),
        .s_rready (br_rready),
        .s_awid   (br_awid),
        .s_awaddr (br_awaddr),
        .s_awlen  (br_awlen),
        .s_awsize (br_awsize),
        .s_awvalid(br_awvalid),
        .s_awready(br_awready),
        .s_wid    (br_wid),
        .s_wdata  (br_wdata),
        .s_wstrb  (br_wstrb),
        .s_wlast  (br_wlast),
        .s_wvalid (br_wvalid),
        .s_wready (br_wready),
        .s_bid    (br_bid),
        .s_bresp  (br_bresp),
        .s_bvalid (br_bvalid),
        .s_bready (br_bready),

        .clk_f    (soc_clk),
        .rst_f    (soc_rst),
        .m_arid   (bd_arid),
        .m_araddr (bd_araddr),
        .m_arlen  (bd_arlen),
        .m_arsize (bd_arsize),
        .m_arvalid(bd_arvalid),
        .m_arready(bd_arready),
        .m_rid    (bd_rid),
        .m_rdata  (bd_rdata),
        .m_rresp  (bd_rresp),
        .m_rlast  (bd_rlast),
        .m_rvalid (bd_rvalid),
        .m_rready (bd_rready),
        .m_awid   (bd_awid),
        .m_awaddr (bd_awaddr),
        .m_awlen  (bd_awlen),
        .m_awsize (bd_awsize),
        .m_awvalid(bd_awvalid),
        .m_awready(bd_awready),
        .m_wid    (bd_wid),
        .m_wdata  (bd_wdata),
        .m_wstrb  (bd_wstrb),
        .m_wlast  (bd_wlast),
        .m_wvalid (bd_wvalid),
        .m_wready (bd_wready),
        .m_bid    (bd_bid),
        .m_bresp  (bd_bresp),
        .m_bvalid (bd_bvalid),
        .m_bready (bd_bready)
    );

    // ===================== DDR3 AXI bridge =====================
    axi_ddr3_bridge u_bridge(
        .clk              (soc_clk),
        .rst              (soc_rst),
        .s_arid           (bd_arid),
        .s_araddr         (bd_araddr),
        .s_arlen          (bd_arlen),
        .s_arsize         (bd_arsize),
        .s_arvalid        (bd_arvalid),
        .s_arready        (bd_arready),
        .s_rid            (bd_rid),
        .s_rdata          (bd_rdata),
        .s_rresp          (bd_rresp),
        .s_rlast          (bd_rlast),
        .s_rvalid         (bd_rvalid),
        .s_rready         (bd_rready),
        .s_awid           (bd_awid),
        .s_awaddr         (bd_awaddr),
        .s_awlen          (bd_awlen),
        .s_awsize         (bd_awsize),
        .s_awvalid        (bd_awvalid),
        .s_awready        (bd_awready),
        .s_wid            (bd_wid),
        .s_wdata          (bd_wdata),
        .s_wstrb          (bd_wstrb),
        .s_wlast          (bd_wlast),
        .s_wvalid         (bd_wvalid),
        .s_wready         (bd_wready),
        .s_bid            (bd_bid),
        .s_bresp          (bd_bresp),
        .s_bvalid         (bd_bvalid),
        .s_bready         (bd_bready),
        .ddr_cmd          (ddr_cmd),
        .ddr_cmd_en       (ddr_cmd_en),
        .ddr_addr         (ddr_addr_w),
        .ddr_cmd_ready    (ddr_cmd_ready),
        .ddr_wr_data      (ddr_wr_data),
        .ddr_wr_data_en   (ddr_wr_data_en),
        .ddr_wr_data_end  (ddr_wr_data_end),
        .ddr_wr_data_mask (ddr_wr_data_mask),
        .ddr_wr_data_rdy  (ddr_wr_data_rdy),
        .ddr_rd_data      (ddr_rd_data),
        .ddr_rd_data_valid(ddr_rd_data_valid)
    );

    // ===================== OpenLA132 CPU =====================
    wire [31:0] zero32 = 32'd0;

    openla132_ip_top x_cpu (
        .clk          (core_clk),
        .hard_resetn  (~core_rst),
        .sleeping     (cpu_sleeping),
        .ext_int      ({7'd0, uart_irq}),
        .cpunum       (10'd0),
        .boot_pc      (32'h1C00_0000),
        .arid         (arid),
        .araddr       (araddr),
        .arlen        (arlen),
        .arsize       (arsize),
        .arburst      (arburst),
        .arlock       (arlock),
        .arcache      (arcache),
        .arprot       (arprot),
        .arvalid      (arvalid),
        .arready      (arready),
        .rid          (rid),
        .rdata        (rdata),
        .rresp        (rresp),
        .rlast        (rlast),
        .rvalid       (rvalid),
        .rready       (rready),
        .awid         (awid),
        .awaddr       (awaddr),
        .awlen        (awlen),
        .awsize       (awsize),
        .awburst      (awburst),
        .awlock       (awlock),
        .awcache      (awcache),
        .awprot       (awprot),
        .awvalid      (awvalid),
        .awready      (awready),
        .wid          (wid),
        .wdata        (wdata),
        .wstrb        (wstrb),
        .wlast        (wlast),
        .wvalid       (wvalid),
        .wready       (wready),
        .bid          (bid),
        .bresp        (bresp),
        .bvalid       (bvalid),
        .bready       (bready),
        // SRAM ports unused (AXI only)
        .inst_sram_en    (),
        .inst_sram_strb  (),
        .inst_sram_wr    (),
        .inst_sram_fetch (),
        .inst_sram_addr  (),
        .inst_sram_wdata (),
        .inst_sram_rdata (zero32),
        .data_sram_en    (),
        .data_sram_strb  (),
        .data_sram_wr    (),
        .data_sram_fetch (),
        .data_sram_addr  (),
        .data_sram_wdata (),
        .data_sram_rdata (zero32),
        .inst_sram_ack   (1'b0),
        .inst_sram_rrdy  (1'b0),
        .inst_sram_resp  (1'b0),
        .data_sram_ack   (1'b0),
        .data_sram_rrdy  (1'b0),
        .data_sram_resp  (1'b0),
        // bus config all disabled
        .ibus0_valid(1'b0), .ibus0_base(32'd0), .ibus0_mask(32'd0),
        .ibus1_valid(1'b0), .ibus1_base(32'd0), .ibus1_mask(32'd0),
        .ibus2_valid(1'b0), .ibus2_base(32'd0), .ibus2_mask(32'd0),
        .ibus3_valid(1'b0), .ibus3_base(32'd0), .ibus3_mask(32'd0),
        .dbus0_valid(1'b0), .dbus0_base(32'd0), .dbus0_mask(32'd0),
        .dbus1_valid(1'b0), .dbus1_base(32'd0), .dbus1_mask(32'd0),
        .dbus2_valid(1'b0), .dbus2_base(32'd0), .dbus2_mask(32'd0),
        .dbus3_valid(1'b0), .dbus3_base(32'd0), .dbus3_mask(32'd0),
        .cjtag_sel   (1'b0),
        .cjtag_trstn (~soc_rst),
        .cjtag_clk   (soc_clk),
        .cjtag_tckc  (1'b0),
        .cjtag_tmsc_i(1'b0),
        .cjtag_tmsc_o(),
        .cjtag_tmsc_oe(),
        .jtag_trstn  (~soc_rst),
        .jtag_tck    (1'b0),
        .jtag_tms    (1'b0),
        .jtag_tdi    (1'b0),
        .jtag_tdo    (),
        .test_mode   (1'b0)
    );

    // ===================== HDMI terminal =====================
    wire hdmi_pwr_en, link_en;
    reg [24:0] pwr_cnt;
    always @(posedge clk50M) begin
        if (!pll_lock)
            pwr_cnt <= 25'd0;
        else if (!pwr_cnt[24])
            pwr_cnt <= pwr_cnt + 1'b1;
    end
    assign hdmi_pwr_en = pwr_cnt[24];

    reg [19:0] link_cnt;
    always @(posedge clk50M) begin
        if (!hdmi_pwr_en)
            link_cnt <= 20'd0;
        else if (!link_cnt[19])
            link_cnt <= link_cnt + 1'b1;
    end
    assign link_en = link_cnt[19];

    reg [15:0] rst_sr;
    always @(posedge clk50M)
        rst_sr <= {rst_sr[14:0], 1'b1};
    wire hdmi_rst_n = rst_sr[15] & pll_lock & link_en;

    assign hdmi1_oe = hdmi_pwr_en;
    assign hdmi2_oe = hdmi_pwr_en;

    wire [23:0] vid_rgb;
    wire vid_hs, vid_vs, vid_de;

    hdmi_text_terminal u_term(
        .clk_sys   (core_clk),
        .rst_sys   (core_rst),
        .char_valid(uart_tx_start_valid),
        .char_data (uart_tx_start_data),
        .pclk      (clk25),
        .rst_pclk  (hdmi_rst_n),
        .rgb       (vid_rgb),
        .hs        (vid_hs),
        .vs        (vid_vs),
        .de        (vid_de)
    );

    dvi_encoder u_dvi1(
        .pixelclk   (clk25),
        .pixelclk5x (clk125),
        .rst_n      (hdmi_rst_n),
        .blue_din   (vid_rgb[7:0]),
        .green_din  (vid_rgb[15:8]),
        .red_din    (vid_rgb[23:16]),
        .hsync      (vid_hs),
        .vsync      (vid_vs),
        .de         (vid_de),
        .tmds_clk_p (hdmi1_clk_p),
        .tmds_clk_n (hdmi1_clk_n),
        .tmds_data_p(hdmi1_dat_p),
        .tmds_data_n(hdmi1_dat_n)
    );

    dvi_encoder u_dvi2(
        .pixelclk   (clk25),
        .pixelclk5x (clk125),
        .rst_n      (hdmi_rst_n),
        .blue_din   (vid_rgb[7:0]),
        .green_din  (vid_rgb[15:8]),
        .red_din    (vid_rgb[23:16]),
        .hsync      (vid_hs),
        .vsync      (vid_vs),
        .de         (vid_de),
        .tmds_clk_p (hdmi2_clk_p),
        .tmds_clk_n (hdmi2_clk_n),
        .tmds_data_p(hdmi2_dat_p),
        .tmds_data_n(hdmi2_dat_n)
    );

    // ===================== LEDs =====================
    reg [24:0] hb_cnt;
    always @(posedge soc_clk)
        if (soc_rst)
            hb_cnt <= 25'd0;
        else
            hb_cnt <= hb_cnt + 25'd1;
    assign led = {ddr_calib_done, hb_cnt[24]};
endmodule
