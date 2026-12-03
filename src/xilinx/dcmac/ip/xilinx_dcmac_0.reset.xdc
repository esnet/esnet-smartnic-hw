# DCMAC core resets are asynchronous inputs synchronized inside the hard block.
# See PG369, Resets: https://docs.amd.com/r/3.0-English/pg369-dcmac/Resets
# Select primitive pins independently of generated wrapper hierarchy names.
# Fabric reset synchronizer stages and all other DCMAC pins remain timed.
set_false_path -to [get_pins -of_objects [get_cells -hierarchical -filter {REF_NAME == DCMAC}] -filter {REF_PIN_NAME == RX_CORE_RESET || REF_PIN_NAME == TX_CORE_RESET}]
