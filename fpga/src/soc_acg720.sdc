// ACG720 LA32 SoC timing constraints
create_clock -name clk50M -period 20.000 -waveform {0 10} [get_ports {clk50M}]
