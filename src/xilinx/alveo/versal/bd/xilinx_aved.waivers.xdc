# Validation-only waiver scoped to xilinx_aved. See README.md for the AVED
# hot-reset arm protocol and the shared PMCPLIRQ[4] connection.
# Accept only the DMA reset-status transfer into this GPIO input synchronizer.
# The software arm bit must be stable before the requested PCIe hot reset.
create_waiver -scoped -type CDC -id CDC-10 -user esnet \
    -description {AVED armed hot-reset status into AXI GPIO readback synchronizer} \
    -from [get_pins {cips/inst/cpm_0/inst/qdma_1_wrapper_i/AXIST.u_demux/int_demux_rst_n_2_reg/C}] \
    -to [get_pins {clock_reset/pcie_mgmt_pdi_reset/pcie_mgmt_pdi_reset_gpio/U0/gpio_core_1/Dual.INPUT_DOUBLE_REGS5/syncstages_ff_reg[0][0]/D}]
