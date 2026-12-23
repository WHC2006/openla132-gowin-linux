# Gowin DDR3 Memory Interface IP generation script for ACG720 (GW5AT-138B).
# Run from the fpga/ directory with Gowin EDA's gw_sh:
#   cd fpga
#   gw_sh ip/gen_ddr3_ip.tcl
# Then copy the generated Verilog file into place:
#   cp ip/DDR3_IP/DDR3_IP.v ip/DDR3_IP.v
# The generated IP files are vendor-generated and are not committed to git.
create_project -name ddr3 -dir ip/ddr3_prj -pn GW5AT-LV138PG484AC1/I0 -device_version B -force
create_ipc -name ddr3 -module_name DDR3_IP -language Verilog -file_name DDR3_IP -dir ../..
set ip [get_ips DDR3_IP]
set_property CONFIG.User_Interface Controller $ip
set_property CONFIG.Memory_Type Components $ip
set_property CONFIG.Memory_Clock 200 $ip
set_property CONFIG.CLK_Ratio 1:4 $ip
set_property CONFIG.Dq_Width 16 $ip
set_property CONFIG.Dram_Width 16 $ip
set_property CONFIG.Rank_Address 1 $ip
set_property CONFIG.Bank_Address 3 $ip
set_property CONFIG.Row_Address 14 $ip
set_property CONFIG.Column_Address 10 $ip
set_property CONFIG.Burst_Mode 8 $ip
set_property CONFIG.Burst_Type SEQ $ip
set_property CONFIG.CAS_Latency 5 $ip
set_property CONFIG.CW_Latency 5 $ip
set_property CONFIG.AXI4_Interface false $ip
generate_target $ip
