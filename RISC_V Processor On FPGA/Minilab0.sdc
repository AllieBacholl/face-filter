create_clock -name board_clock -period 20.000 [get_ports {CLOCK_50}]

# KEY[0] is an asynchronous reset with synchronized release in Minilab0.
set_false_path -from [get_ports {KEY[0]}]
