BOARD ?= av80
COMPONENT_ROOT := ../../..
include $(COMPONENT_ROOT)/config.mk

SRC_FILES = ../../rtl/src/xilinx_dcmac_core_reset.sv
SUBCOMPONENTS = sync.rtl@common util.rtl@common
SIM ?= xsim
REGRESSION ?= 0
SEED ?= 0
waves ?= OFF
ifeq ($(SIM),xsim)
ELAB_OPTS = --debug typical
endif

all: build_test sim
build_test: _build_test
sim: _sim
info: _sim_info
clean: _clean_test _clean_sim
.PHONY: all build_test sim info clean

include $(SCRIPTS_ROOT)/Makefiles/svunit.mk
include $(SCRIPTS_ROOT)/Makefiles/sim.mk
