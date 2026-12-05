SRC_FILES = ../../rtl/src/xilinx_alveo_usplus_cms_cardinfo.sv

SUBCOMPONENTS =

# Exercise the ONS VPD implementation with the same CMS fixture.
ONS_VPD ?= 0
ifeq ($(ONS_VPD),1)
SRC_FILES += $(ONS_ROOT)/src/system_config/system_config_vpd.sv \
             $(ONS_ROOT)/src/qdma_subsystem/qdma_pci_cfg_ext_vpd.sv \
             $(ONS_ROOT)/src/utility/level_trigger_cdc.sv
override DEFINES += ONS_VPD
EXT_LIBS += xpm
else
SRC_FILES += ../../rtl/src/xilinx_alveo_usplus_cardinfo.sv ../../rtl/src/xilinx_alveo_usplus_vpd_cardinfo.sv
SUBCOMPONENTS += xilinx.alveo.vpd.rtl
endif

SUBCOMPONENTS += \
    axi4l.verif@common \
    pci.vpd.verif@common \
    std.rtl@common \
    xilinx.alveo.usplus.cms.verif \
    xilinx.pci.rtl \
    xilinx.pci.verif

include ../test_base.mk
