NUM_FUNCS ?= 2
override DEFINES += NUM_FUNCS=$(NUM_FUNCS)
SUBCOMPONENTS = \
    xilinx.alveo.vpd.rtl \
    xilinx.alveo.cardinfo.rtl \
    axi4l.verif@common \
    xilinx.alveo.pkg \
    xilinx.alveo.regio.rtl \
    pci.vpd.verif@common \
    xilinx.pci.rtl \
    xilinx.pci.verif
include ../../../tests/test_base.mk
