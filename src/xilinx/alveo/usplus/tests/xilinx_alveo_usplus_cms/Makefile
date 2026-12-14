COMPONENT_ROOT := ../../../..
include $(COMPONENT_ROOT)/config.mk

REGRESSION ?= 0
SEED ?= 0
waves ?= OFF
SIM ?= xsim
override RUN_DIR = run_$(BOARD)_$(SEED)

SUBCOMPONENTS = \
    axi4l.verif@common \
    xilinx.alveo.usplus.cms.rtl \
    xilinx.alveo.usplus.cms.regio.rtl
override DEFINES += CMS_VIVADO_VERSION=$(CMS_VIVADO_VERSION)
ifeq ($(BOARD),au250)
override DEFINES += XILINX_USPLUS_CMS_QSFP_IO
endif

all: build_test sim
build_test: _build_test
sim: _sim
clean: _clean_test _clean_sim
.PHONY: all build_test sim clean

include $(SCRIPTS_ROOT)/Makefiles/svunit.mk
include $(SCRIPTS_ROOT)/Makefiles/sim.mk
include $(CFG_ROOT)/vivado.mk

# CMS encodes the Vivado year, release, and patch as six BCD digits.
CMS_VIVADO_PATCH := $(or $(word 3,$(subst ., ,$(VIVADO_ACTIVE_VERSION__MAJOR_MINOR))),0)
CMS_VIVADO_VERSION := $(shell printf '%d' 0x$(subst .,,$(VIVADO_ACTIVE_VERSION__MAJOR))$(CMS_VIVADO_PATCH))
