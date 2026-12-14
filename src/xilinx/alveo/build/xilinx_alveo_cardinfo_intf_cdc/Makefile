BOARD ?= au55c
COMPONENT_ROOT := ../../..
include $(COMPONENT_ROOT)/config.mk

TOP = xilinx_alveo_cardinfo_intf_cdc_wrapper
SUBCOMPONENTS = xilinx.alveo.cardinfo.rtl

all: opt validate
pre_synth: _pre_synth
synth: _build_core_synth
opt: _build_core_opt
validate: _build_core_validate
info: _build_core_info
clean: _build_clean
.PHONY: all pre_synth synth opt validate info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_build_core.mk
