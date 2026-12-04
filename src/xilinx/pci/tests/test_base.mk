# -----------------------------------------------
# Component setup
# -----------------------------------------------
COMPONENT_ROOT := ../../..

include $(COMPONENT_ROOT)/config.mk

# -----------------------------------------------
# Configuration
# Note: these parameters can also be provided
#       at the command line, e.g.:
#       make REGRESSION=1
#       make waves=ON
#       make SEED=29 waves=ON
#       make SIM=verilator
# -----------------------------------------------
REGRESSION ?= 0
SEED ?= 0
waves ?= OFF
SIM ?= xsim

# ----------------------------------------------------
# Additional sources
# ----------------------------------------------------
SRC_FILES = $(SMARTNIC_ROOT)/src/xilinx/alveo/usplus/rtl/src/xilinx_alveo_usplus_cms_cardinfo.sv

# Exercise the independent ONS bridge with the same integration tests.
ONS_VPD ?= 0
ifeq ($(ONS_VPD),1)
SRC_FILES += $(ONS_ROOT)/src/system_config/system_config_vpd.sv \
             $(ONS_ROOT)/src/qdma_subsystem/qdma_pci_cfg_ext_vpd.sv \
             $(ONS_ROOT)/src/utility/level_trigger_cdc.sv
override DEFINES += ONS_VPD
else
SRC_FILES += $(SMARTNIC_ROOT)/src/xilinx/alveo/usplus/rtl/src/xilinx_alveo_usplus_vpd_cardinfo.sv
endif

# ----------------------------------------------------
# Dependencies
#   List subcomponent and external library dependencies
#   (see $SCRIPTS_ROOT/Makefiles/templates/dependencies.mk for details)
# ----------------------------------------------------
SUBCOMPONENTS = \
    xilinx.qdma.rtl \
    sync.rtl@common \
    axi4l.rtl@common \
    axi4s.rtl@common \
    axi4l.verif@common \
    pci.vpd.pkg@common \
    pci.vpd.verif@common \
    xilinx.alveo.usplus.cms.verif \
    xilinx.pci.pkg \
    xilinx.pci.rtl \
    xilinx.pci.verif

EXT_LIBS =

# ----------------------------------------------------
# Defines
#   List macro definitions.
#   Macros listed here will add to any defines set at
#   command line, as e.g.:
#     make DEFINES="DEBUG FAST=TRUE"
# ----------------------------------------------------
override DEFINES +=

# ----------------------------------------------------
# Run-time arguments
#   List runtime arguments passed to simulator as
#   plusarg (+ARG) references.
#   Arguments listed here will add to any arguments
#   set at the command line, as e.g.:
#   make PLUSARGS="FAST_SIM MODE=1"
# ----------------------------------------------------
override PLUSARGS +=

# ----------------------------------------------------
# Options
# ----------------------------------------------------
COMPILE_OPTS =
ifeq ($(SIM),xsim)
ELAB_OPTS = --debug typical
endif
SIM_OPTS =

# ----------------------------------------------------
# Targets
# ----------------------------------------------------
all: build_test sim

build_test: _build_test
sim:        _sim
info:       _sim_info
clean:      _clean_test _clean_sim

.PHONY: all build_test sim info clean

# ----------------------------------------------------
# Import SVUNIT build targets/configuration
# ----------------------------------------------------
include $(SCRIPTS_ROOT)/Makefiles/svunit.mk

# ----------------------------------------------------
# Import sim targets (backend selected by SIM variable)
# ----------------------------------------------------
include $(SCRIPTS_ROOT)/Makefiles/sim.mk
