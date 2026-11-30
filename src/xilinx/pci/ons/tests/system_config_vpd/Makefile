COMPONENT_ROOT := ../../../..
include $(COMPONENT_ROOT)/config.mk

REGRESSION ?= 0
SIM ?= xsim
SEED ?= 0
waves ?= OFF

SRC_FILES = $(ONS_ROOT)/src/system_config/system_config_vpd.sv
SUBCOMPONENTS = pci.vpd.verif@common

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
