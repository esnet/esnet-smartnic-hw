BOARD ?= au55c
COMPONENT_ROOT := ../../../..
include $(COMPONENT_ROOT)/config.mk

TOP = system_config_vpd
SRC_FILES = $(ONS_ROOT)/src/system_config/system_config_vpd.sv
SUBCOMPONENTS =

all: opt
pre_synth: _pre_synth
synth: _build_core_synth
opt: _build_core_opt
info: _build_core_info
clean: _build_clean
.PHONY: all pre_synth synth opt info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_build_core.mk
