COMPONENT_ROOT := ../../..
include $(COMPONENT_ROOT)/config.mk

SUBCOMPONENTS = xilinx.alveo.cardinfo.pkg sync.rtl@common

all: compile synth
compile: _compile_sim
synth: _compile_synth
info: _compile_info
clean: _compile_clean
.PHONY: all compile synth info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_compile.mk
