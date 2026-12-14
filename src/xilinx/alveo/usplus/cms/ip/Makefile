COMPONENT_ROOT := ../../../..
include $(COMPONENT_ROOT)/config.mk

IP_LIST = xilinx_usplus_cms_subsystem
CMS_DCP = $(COMPONENT_OUT_PATH)/xilinx_usplus_cms_subsystem/xilinx_usplus_cms_subsystem.dcp
CMS_SIM_NETLIST = $(COMPONENT_OUT_PATH)/xilinx_usplus_cms_subsystem/xilinx_usplus_cms_subsystem_sim_netlist.v
SRC_FILES = $(CMS_SIM_NETLIST)
EXT_LIBS = unisims_ver unimacro_ver secureip xpm

all: ip compile synth
ip: _ip
compile: _ip_compile
synth: _ip_synth
info: _ip_info
clean: _ip_clean
.PHONY: all ip compile synth info clean

include $(SCRIPTS_ROOT)/Makefiles/vivado_manage_ip.mk

# Use a functional netlist so simulation is independent of the generated
# block-design instance names.
$(CMS_SIM_NETLIST): $(CMS_DCP) cms_sim.tcl
	@vivado -mode batch -nojournal -nolog -source cms_sim.tcl -tclargs $(CMS_DCP) $@
