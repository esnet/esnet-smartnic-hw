# Component setup
BOARD ?= av80
COMPONENT_ROOT := ../../../..
include $(COMPONENT_ROOT)/config.mk

TOP = xilinx_alveo_versal_card_info_wrapper
SRC_FILES = ../../rtl/src/xilinx_alveo_versal_card_info.sv
SUBCOMPONENTS = axi4l.rtl@common xilinx.alveo.cardinfo.rtl xilinx.alveo.versal.regio.rtl

# Hold closure is checked after placement/routing in the integrated design.
all: opt
pre_synth: _pre_synth
synth: _build_core_synth
opt: _build_core_opt
info: _build_core_info
clean: _build_clean
.PHONY: all pre_synth synth opt info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_build_core.mk
