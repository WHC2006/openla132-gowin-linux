set_device -name GW5AT-138 -device_version B GW5AT-LV138PG484AC1/I0

add_file -type verilog src/openla132_all.v
add_file -type verilog src/soc_pll.v
add_file -type verilog src/bootrom.v
add_file -type verilog src/font_rom.v
add_file -type verilog src/char_ram.v
add_file -type verilog src/uart_16550_bus.v
add_file -type verilog src/sd_spi_master.v
add_file -type verilog src/async_fifo.v
add_file -type verilog src/axi_cdc_bridge.v
add_file -type verilog src/axi_ddr3_bridge.v
add_file -type verilog src/soc_interconnect.v
add_file -type verilog src/hdmi_text_terminal.v
add_file -type verilog src/oddr_serializer.v
add_file -type verilog src/dvi_encoder.v
add_file -type verilog src/soc_top.v
add_file -type verilog ip/DDR3_IP.v

add_file -type cst src/soc_acg720.cst
add_file -type sdc src/soc_acg720.sdc

set_option -top_module soc_top
set_option -include_path src
set_option -include_path src/openla132/include
set_option -verilog_std v2001
run pnr
