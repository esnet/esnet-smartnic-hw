OFFSET_EDGE_CASES ?= 0
override DEFINES += OFFSET_EDGE_CASES=$(OFFSET_EDGE_CASES)

SRC_FILES = \
    ../../rtl/src/xilinx_alveo_usplus_cardinfo.sv \
    ../../rtl/src/xilinx_alveo_usplus_cms_cardinfo.sv
SUBCOMPONENTS = \
    xilinx.alveo.vpd.rtl \
    xilinx.alveo.cardinfo.rtl \
    xilinx.alveo.pkg \
    xilinx.alveo.regio.rtl \
    axi4l.verif@common \
    pci.vpd.verif@common \
    xilinx.pci.rtl \
    xilinx.alveo.usplus.pkg \
    xilinx.alveo.usplus.regio.rtl \
    xilinx.pci.verif \
    xilinx.alveo.usplus.cms.verif
ELAB_OPTS = --debug typical
include ../test_base.mk
