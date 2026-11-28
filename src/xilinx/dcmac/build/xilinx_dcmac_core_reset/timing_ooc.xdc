create_clock -name init_clk -period 10 [get_ports init_clk]
create_clock -name core_clk -period 1.28 [get_ports core_clk]
set_input_delay -clock init_clk 1 [get_ports {rx_done_in[*] tx_done_in[*]}]
