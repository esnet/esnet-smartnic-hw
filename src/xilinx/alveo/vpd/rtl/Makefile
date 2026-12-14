COMPONENT_ROOT := ../../..
include $(COMPONENT_ROOT)/config.mk

SUBCOMPONENTS = \
    axi4l.rtl@common \
    pci.vpd.rtl@common \
    std.rtl@common \
    xilinx.alveo.cardinfo.pkg \
    xilinx.alveo.cardinfo.rtl \
    xilinx.alveo.pkg \
    xilinx.alveo.regio.rtl \
    xilinx.pci.rtl

all: compile synth
compile: _compile_sim
synth: _compile_synth
info: _compile_info
clean: _compile_clean
.PHONY: all compile synth info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_compile.mk
