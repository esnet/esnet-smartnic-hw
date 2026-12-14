COMPONENT_ROOT := ../../../..
include $(COMPONENT_ROOT)/config.mk

SUBCOMPONENTS = \
    xilinx.alveo.usplus.cms.ip \
    xilinx.alveo.usplus.cms.pkg \
    axi4l.rtl@common \
    std.rtl@common

ifeq ($(BOARD),au250)
DEFINES += XILINX_USPLUS_CMS_QSFP_IO
endif

all: compile synth
compile: _compile_sim
synth: _compile_synth
info: _compile_info
clean: _compile_clean
.PHONY: all compile synth info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_compile.mk
