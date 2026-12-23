// GW5AT-138B triple PLL:
//   HDMI PLL : 50MHz in -> VCO 1000MHz -> CLKOUT0 = /40 =  25MHz pixel clock
//                                         CLKOUT1 = /8  = 125MHz 5x pixel clock
//   DDR  PLL : 50MHz in -> VCO  800MHz -> CLKOUT0 = /4  = 200MHz DDR3 memory_clk
//   CPU  PLL : 50MHz in -> VCO 1200MHz -> CLKOUT0 = /50 =  24MHz SoC core clock
//   NOTE: DDR3 PHY requires an even divider (50% duty) for memory_clk.
//         VCO 1000MHz / 5 = 200MHz is an odd divider (40% duty) and breaks calibration.
module soc_pll(input clkin, input reset, output clk200, output clk125, output clk25, output clk24, output lock);
    wire gw_gnd = 1'b0;
    wire gw_vcc = 1'b1;
    wire c3, c4, c5, c6, fbout, c7, c8, c9, c10;
    wire lock_hdmi, lock_ddr, lock_cpu;

    // ---------------- HDMI PLL: VCO 1000MHz ----------------
    PLL u_pll_hdmi (
        .CLKOUT0(clk25),
        .CLKOUT1(clk125),
        .CLKOUT2(c3),
        .CLKOUT3(c4),
        .CLKOUT4(c5),
        .CLKOUT5(c6),
        .CLKOUT6(c7),
        .CLKFBOUT(fbout),
        .CLKIN (clkin),
        .CLKFB (gw_gnd),
        .LOCK  (lock_hdmi),
        .RESET (reset),
        .PLLPWD(gw_gnd),
        .RESET_I(gw_gnd),
        .RESET_O(gw_gnd),
        .ENCLK0(gw_vcc),
        .ENCLK1(gw_vcc),
        .ENCLK2(gw_gnd),
        .ENCLK3(gw_gnd),
        .ENCLK4(gw_gnd),
        .ENCLK5(gw_gnd),
        .ENCLK6(gw_gnd),
        .FBDSEL({6{gw_gnd}}),
        .IDSEL({6{gw_gnd}}),
        .MDSEL({7{gw_gnd}}),
        .MDSEL_FRAC({3{gw_gnd}}),
        .ODSEL0({7{gw_gnd}}),
        .ODSEL0_FRAC({3{gw_gnd}}),
        .ODSEL1({7{gw_gnd}}),
        .ODSEL2({7{gw_gnd}}),
        .ODSEL3({7{gw_gnd}}),
        .ODSEL4({7{gw_gnd}}),
        .ODSEL5({7{gw_gnd}}),
        .ODSEL6({7{gw_gnd}}),
        .DT0({4{gw_gnd}}),
        .DT1({4{gw_gnd}}),
        .DT2({4{gw_gnd}}),
        .DT3({4{gw_gnd}}),
        .PSSEL({3{gw_gnd}}),
        .PSDIR(gw_gnd),
        .PSPULSE(gw_gnd),
        .SSCPOL(gw_gnd),
        .SSCON (gw_gnd),
        .SSCMDSEL({7{gw_gnd}}),
        .SSCMDSEL_FRAC({3{gw_gnd}}),
        .ICPSEL({6{gw_gnd}}),
        .LPFRES({3{gw_gnd}}),
        .LPFCAP({2{gw_gnd}})
    );
    defparam u_pll_hdmi.FCLKIN    = "50";
    defparam u_pll_hdmi.IDIV_SEL  = 1;
    defparam u_pll_hdmi.FBDIV_SEL = 1;
    defparam u_pll_hdmi.MDIV_SEL  = 20;
    defparam u_pll_hdmi.MDIV_FRAC_SEL = 0;
    defparam u_pll_hdmi.ODIV0_SEL = 40;
    defparam u_pll_hdmi.ODIV0_FRAC_SEL = 0;
    defparam u_pll_hdmi.ODIV1_SEL = 8;
    defparam u_pll_hdmi.ODIV2_SEL = 32;
    defparam u_pll_hdmi.CLKOUT0_EN = "TRUE";
    defparam u_pll_hdmi.CLKOUT1_EN = "TRUE";
    defparam u_pll_hdmi.CLKOUT2_EN = "FALSE";
    defparam u_pll_hdmi.CLKFB_SEL  = "INTERNAL";
    defparam u_pll_hdmi.CLK0_OUT_SEL = 1'b0;
    defparam u_pll_hdmi.CLK1_OUT_SEL = 1'b0;
    defparam u_pll_hdmi.CLK2_OUT_SEL = 1'b0;
    defparam u_pll_hdmi.CLK3_OUT_SEL = 1'b0;
    defparam u_pll_hdmi.CLK4_OUT_SEL = 1'b0;
    defparam u_pll_hdmi.CLK5_OUT_SEL = 1'b0;
    defparam u_pll_hdmi.CLK6_OUT_SEL = 1'b0;

    // ---------------- DDR PLL: VCO 800MHz, /4 = 200MHz ----------------
    PLL u_pll_ddr (
        .CLKOUT0(clk200),
        .CLKOUT1(c3),
        .CLKOUT2(c4),
        .CLKOUT3(c5),
        .CLKOUT4(c6),
        .CLKOUT5(c8),
        .CLKOUT6(c9),
        .CLKFBOUT(c10),
        .CLKIN (clkin),
        .CLKFB (gw_gnd),
        .LOCK  (lock_ddr),
        .RESET (reset),
        .PLLPWD(gw_gnd),
        .RESET_I(gw_gnd),
        .RESET_O(gw_gnd),
        .ENCLK0(gw_vcc),
        .ENCLK1(gw_gnd),
        .ENCLK2(gw_gnd),
        .ENCLK3(gw_gnd),
        .ENCLK4(gw_gnd),
        .ENCLK5(gw_gnd),
        .ENCLK6(gw_gnd),
        .FBDSEL({6{gw_gnd}}),
        .IDSEL({6{gw_gnd}}),
        .MDSEL({7{gw_gnd}}),
        .MDSEL_FRAC({3{gw_gnd}}),
        .ODSEL0({7{gw_gnd}}),
        .ODSEL0_FRAC({3{gw_gnd}}),
        .ODSEL1({7{gw_gnd}}),
        .ODSEL2({7{gw_gnd}}),
        .ODSEL3({7{gw_gnd}}),
        .ODSEL4({7{gw_gnd}}),
        .ODSEL5({7{gw_gnd}}),
        .ODSEL6({7{gw_gnd}}),
        .DT0({4{gw_gnd}}),
        .DT1({4{gw_gnd}}),
        .DT2({4{gw_gnd}}),
        .DT3({4{gw_gnd}}),
        .PSSEL({3{gw_gnd}}),
        .PSDIR(gw_gnd),
        .PSPULSE(gw_gnd),
        .SSCPOL(gw_gnd),
        .SSCON (gw_gnd),
        .SSCMDSEL({7{gw_gnd}}),
        .SSCMDSEL_FRAC({3{gw_gnd}}),
        .ICPSEL({6{gw_gnd}}),
        .LPFRES({3{gw_gnd}}),
        .LPFCAP({2{gw_gnd}})
    );
    defparam u_pll_ddr.FCLKIN    = "50";
    defparam u_pll_ddr.IDIV_SEL  = 1;
    defparam u_pll_ddr.FBDIV_SEL = 1;
    defparam u_pll_ddr.MDIV_SEL  = 16;
    defparam u_pll_ddr.MDIV_FRAC_SEL = 0;
    defparam u_pll_ddr.ODIV0_SEL = 4;
    defparam u_pll_ddr.ODIV0_FRAC_SEL = 0;
    defparam u_pll_ddr.ODIV1_SEL = 32;
    defparam u_pll_ddr.ODIV2_SEL = 32;
    defparam u_pll_ddr.CLKOUT0_EN = "TRUE";
    defparam u_pll_ddr.CLKOUT1_EN = "FALSE";
    defparam u_pll_ddr.CLKOUT2_EN = "FALSE";
    defparam u_pll_ddr.CLKFB_SEL  = "INTERNAL";
    defparam u_pll_ddr.CLK0_OUT_SEL = 1'b0;
    defparam u_pll_ddr.CLK1_OUT_SEL = 1'b0;
    defparam u_pll_ddr.CLK2_OUT_SEL = 1'b0;
    defparam u_pll_ddr.CLK3_OUT_SEL = 1'b0;
    defparam u_pll_ddr.CLK4_OUT_SEL = 1'b0;
    defparam u_pll_ddr.CLK5_OUT_SEL = 1'b0;
    defparam u_pll_ddr.CLK6_OUT_SEL = 1'b0;

    // ---------------- CPU PLL: VCO 1200MHz, /50 = 24MHz ----------------
    PLL u_pll_cpu (
        .CLKOUT0(clk24),
        .CLKOUT1(),
        .CLKOUT2(),
        .CLKOUT3(),
        .CLKOUT4(),
        .CLKOUT5(),
        .CLKOUT6(),
        .CLKFBOUT(),
        .CLKIN (clkin),
        .CLKFB (gw_gnd),
        .LOCK  (lock_cpu),
        .RESET (reset),
        .PLLPWD(gw_gnd),
        .RESET_I(gw_gnd),
        .RESET_O(gw_gnd),
        .ENCLK0(gw_vcc),
        .ENCLK1(gw_gnd),
        .ENCLK2(gw_gnd),
        .ENCLK3(gw_gnd),
        .ENCLK4(gw_gnd),
        .ENCLK5(gw_gnd),
        .ENCLK6(gw_gnd),
        .FBDSEL({6{gw_gnd}}),
        .IDSEL({6{gw_gnd}}),
        .MDSEL({7{gw_gnd}}),
        .MDSEL_FRAC({3{gw_gnd}}),
        .ODSEL0({7{gw_gnd}}),
        .ODSEL0_FRAC({3{gw_gnd}}),
        .ODSEL1({7{gw_gnd}}),
        .ODSEL2({7{gw_gnd}}),
        .ODSEL3({7{gw_gnd}}),
        .ODSEL4({7{gw_gnd}}),
        .ODSEL5({7{gw_gnd}}),
        .ODSEL6({7{gw_gnd}}),
        .DT0({4{gw_gnd}}),
        .DT1({4{gw_gnd}}),
        .DT2({4{gw_gnd}}),
        .DT3({4{gw_gnd}}),
        .PSSEL({3{gw_gnd}}),
        .PSDIR(gw_gnd),
        .PSPULSE(gw_gnd),
        .SSCPOL(gw_gnd),
        .SSCON (gw_gnd),
        .SSCMDSEL({7{gw_gnd}}),
        .SSCMDSEL_FRAC({3{gw_gnd}}),
        .ICPSEL({6{gw_gnd}}),
        .LPFRES({3{gw_gnd}}),
        .LPFCAP({2{gw_gnd}})
    );
    defparam u_pll_cpu.FCLKIN    = "50";
    defparam u_pll_cpu.IDIV_SEL  = 1;
    defparam u_pll_cpu.FBDIV_SEL = 1;
    defparam u_pll_cpu.MDIV_SEL  = 24;
    defparam u_pll_cpu.MDIV_FRAC_SEL = 0;
    defparam u_pll_cpu.ODIV0_SEL = 50;
    defparam u_pll_cpu.ODIV0_FRAC_SEL = 0;
    defparam u_pll_cpu.ODIV1_SEL = 32;
    defparam u_pll_cpu.ODIV2_SEL = 32;
    defparam u_pll_cpu.CLKOUT0_EN = "TRUE";
    defparam u_pll_cpu.CLKOUT1_EN = "FALSE";
    defparam u_pll_cpu.CLKOUT2_EN = "FALSE";
    defparam u_pll_cpu.CLKFB_SEL  = "INTERNAL";
    defparam u_pll_cpu.CLK0_OUT_SEL = 1'b0;
    defparam u_pll_cpu.CLK1_OUT_SEL = 1'b0;
    defparam u_pll_cpu.CLK2_OUT_SEL = 1'b0;
    defparam u_pll_cpu.CLK3_OUT_SEL = 1'b0;
    defparam u_pll_cpu.CLK4_OUT_SEL = 1'b0;
    defparam u_pll_cpu.CLK5_OUT_SEL = 1'b0;
    defparam u_pll_cpu.CLK6_OUT_SEL = 1'b0;

    assign lock = lock_hdmi & lock_ddr & lock_cpu;
endmodule
