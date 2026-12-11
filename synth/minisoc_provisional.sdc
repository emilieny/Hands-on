# Provisional timing constraints for the MiniSoC AES RTL.
# Uses only the maximum interface frequencies stated in Block Guide v1.0.0.
# Replace these assumptions with instructor-provided synthesis targets before
# treating any timing result as sign-off.

# clk: 2 GHz reference (0.5 ns period).
create_clock -name clk -period 0.5 [get_ports clk]

# PLL mock output supports selectable /1, /2, /4, and /8 modes.
# Model every supported mode on the PLL output so each case can be reviewed.
create_generated_clock -name sys_clk_div1 \
    -source [get_ports clk] -divide_by 1 [get_pins pll/sys_clk]
create_generated_clock -add -name sys_clk_div2 \
    -source [get_ports clk] -divide_by 2 [get_pins pll/sys_clk]
create_generated_clock -add -name sys_clk_div4 \
    -source [get_ports clk] -divide_by 4 [get_pins pll/sys_clk]
create_generated_clock -add -name sys_clk_div8 \
    -source [get_ports clk] -divide_by 8 [get_pins pll/sys_clk]

# Maximum interface rates from Block Guide v1.0.0.
create_clock -name spi_sclk -period 40.0 [get_ports spi_sclk]
create_clock -name mem_clk -period 5.0 [get_ports mem_clk]

# SPI and MEMORY DATA clocks are independent of clk/sys_clk. clk and the
# selectable PLL output clocks remain in the same related-clock group.
# These broad groups cut inter-group timing paths; review against the final
# synchronizer and memory-mux implementation before sign-off.
set_clock_groups -asynchronous \
    -group [get_clocks {clk sys_clk_div1 sys_clk_div2 sys_clk_div4 sys_clk_div8}] \
    -group [get_clocks spi_sclk] \
    -group [get_clocks mem_clk]

# I/O delays, clock uncertainty, input transition, and output load were not
# specified. Zero I/O delays are provisional placeholders only, not sign-off
# assumptions; replace them with interface timing supplied by the instructor.
set_input_delay -min 0.0 -clock spi_sclk [get_ports {spi_cs_n spi_mosi}]
set_input_delay -max 0.0 -clock spi_sclk [get_ports {spi_cs_n spi_mosi}]
set_output_delay -clock_fall -min 0.0 -clock spi_sclk [get_ports spi_miso]
set_output_delay -clock_fall -max 0.0 -clock spi_sclk [get_ports spi_miso]

set_input_delay -min 0.0 -clock mem_clk \
    [get_ports {mem_i_data[*] mem_i_wr_en mem_i_addr[*]}]
set_input_delay -max 0.0 -clock mem_clk \
    [get_ports {mem_i_data[*] mem_i_wr_en mem_i_addr[*]}]
set_output_delay -min 0.0 -clock mem_clk [get_ports {mem_o_data[*]}]
set_output_delay -max 0.0 -clock mem_clk [get_ports {mem_o_data[*]}]

# rst_n is an asynchronous reset input and is intentionally not assigned an
# interface clock delay here.
