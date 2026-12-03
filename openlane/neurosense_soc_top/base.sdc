create_clock -name clk -period 35.0 [get_ports clk]
create_generated_clock -name core_clk -source [get_ports clk] -divide_by 1 [get_nets core_clk]

set_clock_uncertainty 0.25 [get_clocks {clk core_clk}]
set_clock_transition  0.15 [get_clocks {clk core_clk}]

set in_ports  [get_ports {rst_n scan_en adc_valid adc_data* s_axi_awaddr* s_axi_awprot* s_axi_awvalid s_axi_wdata* s_axi_wstrb* s_axi_wvalid s_axi_bready s_axi_araddr* s_axi_arprot* s_axi_arvalid s_axi_rready}]
set out_ports [get_ports {host_irq pmu_state_out* s_axi_awready s_axi_wready s_axi_bresp* s_axi_bvalid s_axi_arready s_axi_rdata* s_axi_rresp* s_axi_rvalid}]

set_input_delay  3.0 -clock clk $in_ports
set_output_delay 3.0 -clock clk $out_ports
set_false_path -from [get_ports rst_n]
