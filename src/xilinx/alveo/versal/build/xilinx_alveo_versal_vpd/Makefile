BOARD ?= av80
COMPONENT_ROOT := ../../../..
include $(COMPONENT_ROOT)/config.mk

TOP = xilinx_alveo_versal_vpd_wrapper
SRC_FILES = ../../rtl/src/xilinx_alveo_versal_card_info.sv ../../../rtl/src/xilinx_alveo_vpd.sv
SUBCOMPONENTS = xilinx.alveo.cardinfo.rtl axi4l.rtl@common pci.vpd.rtl@common xilinx.alveo.versal.regio.rtl xilinx.alveo.regio.rtl xilinx.alveo.pkg xilinx.pci.rtl

all: check
pre_synth: _pre_synth
synth: _build_core_synth
opt: _build_core_opt
check: opt
	@cd $(COMPONENT_OUT_PATH) && $(VIVADO_CMD_BASE) -mode batch -source $(abspath check.tcl) -tclargs $(abspath $(PROJ_DIR)/$(PROJ_NAME).runs/impl_1/$(TOP)_opt.dcp)
info: _build_core_info
clean: _build_clean
.PHONY: all pre_synth synth opt check info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_build_core.mk
