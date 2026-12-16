create_clock -name board_clock -period 20.000 [get_ports {CLOCK_50}]
create_generated_clock -name pixel_clock -source [get_ports {CLOCK_50}] \
    -divide_by 2 [get_ports {VGA_CLK}]

# Switch, button, and PS/2 inputs enter through synchronizers.
set_false_path -from [get_ports {KEY[*] SW[*] PS2_CLK PS2_DAT}]
