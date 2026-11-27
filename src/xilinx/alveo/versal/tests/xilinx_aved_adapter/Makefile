# -----------------------------------------------
# Configuration
# -----------------------------------------------
REGRESSION = 0
SEED ?= 0
waves ?= OFF

# ----------------------------------------------------
# Defines / plusargs / options
# ----------------------------------------------------
override DEFINES +=
override PLUSARGS +=

COMPILE_OPTS =
ELAB_OPTS =
SIM_OPTS =

# ----------------------------------------------------
# Dependencies
# ----------------------------------------------------
SUBCOMPONENTS = \
    axi4.verif@common \
    axi4l.verif@common \
    xilinx.alveo.versal.regio.rtl \
    xilinx.pci.verif \
    pci.vpd.verif@common \
    xilinx.alveo.versal.pkg \
    xilinx.alveo.versal.shell.rtl \
    core.stub.rtl

# -----------------------------------------------
# Use common testcase Makefile
# -----------------------------------------------
include ../test_base.mk
