# shell_proj_config.mk
#
# Project-level configuration for shell builds.
#
# Creates a local build directory tree containing:
#   $(BUILD_DIR)/config.mk                         - project config
#   $(BUILD_DIR)/src/Makefile                      - library dispatch
#   $(BUILD_DIR)/src/config.mk                     - library config
#   $(BUILD_DIR)/src/esnet_smartnic/config.mk      - component config
#   $(BUILD_DIR)/src/esnet_smartnic/build/Makefile - component build Makefile
#
# BUILD_DIR defaults to build/$(BOARD) so multiple board targets can
# coexist as build/av80/, build/av90/, etc.
#
# Reconfiguration refreshes generated targets when this include changes, or
# when recorded build parameters change (BOARD, CORE_BUILD_REF, APP_BUILD_REF,
# APP_SRC_DIR, SMARTNIC_ROOT, Vivado version).
# A stamp file is written to build/$(BOARD).config and compared
# using cmp -s before overwriting, matching the pattern used in
# vivado_compile.mk for sources.tcl.
#
# Required inputs (set before including this file):
#   SMARTNIC_ROOT  - absolute path to the esnet-smartnic-hw repo root
#
# Optional inputs:
#   BOARD          - target board (default: av80)
#   CORE_BUILD_REF - core component ref (default: core.stub.build)
#   APP_BUILD_REF  - app component ref (default: empty); passed into the generated
#                    component Makefile for shell_build_base.mk to consume
#   APP_REGIO_REF  - app regio component ref (default: empty); when set, the app
#                    register map is built and smartnic_app_decoder.yaml is placed
#                    in the regio IR directory for core_decoder.yaml to include
#   BUILD_DIR      - build root (default: $(CURDIR)/build/$(BOARD))
#   APP_SRC_DIR    - path to the application's src/ directory (default: empty)

# -----------------------------------------------
# Defaults
# -----------------------------------------------
BOARD          ?= av80
CORE_BUILD_REF ?= core.stub.build
APP_BUILD_REF  ?=
APP_REGIO_REF  ?=
BUILD_DIR      ?= $(CURDIR)/build/$(BOARD)
APP_SRC_DIR    ?=
P4_IGR_FILE    ?=
P4_EGR_FILE    ?=

# -----------------------------------------------
# Paths (modelled on app_config_base.mk — no config.mk include)
# -----------------------------------------------
__SPC_SMARTNIC_ROOT  := $(abspath $(SMARTNIC_ROOT))
__SPC_APP_SRC_DIR    := $(if $(APP_SRC_DIR),$(abspath $(APP_SRC_DIR)),)
LIB_ROOT             := $(__SPC_SMARTNIC_ROOT)/esnet-fpga-library
CFG_ROOT             := $(__SPC_SMARTNIC_ROOT)/cfg
include $(LIB_ROOT)/paths.mk
include $(__SPC_SMARTNIC_ROOT)/paths.mk
include $(SCRIPTS_ROOT)/Makefiles/component_funcs.mk

XILINX_VIVADO__VERSION := $(firstword $(sort $(subst /, ,$(XILINX_VIVADO))))

__SPC_BUILD_SRC_DIR  := $(BUILD_DIR)/src
__SPC_BUILD_OUT_DIR  := $(BUILD_DIR)/out
__SPC_ESNET_DIR      := $(__SPC_BUILD_SRC_DIR)/esnet_smartnic
__SPC_COMP_DIR       := $(__SPC_ESNET_DIR)/build

# -----------------------------------------------
# Library name and qualifier
# -----------------------------------------------
SMARTNIC_LIB_NAME := smartnic
__SPC_LIB_SUFFIX  := @$(SMARTNIC_LIB_NAME)

# -----------------------------------------------
# Cell DCP path and cell string computation
#
# Computed at configure time so that CORE_CELL_DCPS and APP_CELL_DCPS
# can be written as resolved literals into the generated Makefile,
# avoiding any parse-time ordering or environment-propagation issues.
# -----------------------------------------------
__SPC_CORE_DCP           := $(call get_lib_component_out_path_from_ref,\
    $(CORE_BUILD_REF)$(__SPC_LIB_SUFFIX),$(__SPC_BUILD_OUT_DIR))/core.synth.dcp
__SPC_APP_DCP            := $(if $(APP_BUILD_REF),$(call get_lib_component_out_path_from_ref,\
    $(APP_BUILD_REF),$(__SPC_BUILD_OUT_DIR))/smartnic_app.synth.dcp,)
__SPC_VITISNETP4_IGR_DCP := $(__SPC_BUILD_OUT_DIR)/vitisnetp4_igr/ip/vitisnetp4_igr/vitisnetp4_igr.dcp
__SPC_VITISNETP4_EGR_DCP := $(__SPC_BUILD_OUT_DIR)/vitisnetp4_egr/ip/vitisnetp4_egr/vitisnetp4_egr.dcp

__SPC_APP_CELL            := i_core/i_smartnic_wrapper/smartnic/smartnic_app
__SPC_VITISNETP4_IGR_CELL := $(__SPC_APP_CELL)/smartnic_app_igr_p4_inst/vitisnetp4_igr_wrapper_inst/i_vitisnetp4_igr
__SPC_VITISNETP4_EGR_CELL := $(__SPC_APP_CELL)/smartnic_app_egr_p4_inst/vitisnetp4_egr_wrapper_inst/i_vitisnetp4_egr

__SPC_CORE_CELL_DCPS := i_core:$(__SPC_CORE_DCP)
__SPC_APP_CELL_DCPS  := $(if $(APP_BUILD_REF),\
    $(__SPC_APP_CELL):$(__SPC_APP_DCP) \
    $(if $(P4_IGR_FILE),$(__SPC_VITISNETP4_IGR_CELL):$(__SPC_VITISNETP4_IGR_DCP),) \
    $(if $(P4_EGR_FILE),$(__SPC_VITISNETP4_EGR_CELL):$(__SPC_VITISNETP4_EGR_DCP),),)

# -----------------------------------------------
# Config stamp
#
# Records the parameters that affect the generated files.  The sentinel
# depends on this stamp; the stamp is only updated when its content
# changes, so an unmodified configuration does not trigger a reconfigure.
# -----------------------------------------------
__SPC_CONFIGURED := $(__SPC_COMP_DIR)/.configured

# Stamp and tmp file live beside BUILD_DIR (not inside it) so they survive
# a clean and are not disturbed when BUILD_DIR is backed up or recreated.
__SPC_STAMP     := $(CURDIR)/build/$(BOARD).config
__SPC_STAMP_TMP := $(CURDIR)/build/$(BOARD).config.tmp

# The stamp file is written (or left unchanged) before configure runs.
# Depends on the including Makefile as a normal prerequisite so that
# editing it (changing CORE_BUILD_REF, BOARD, etc.) always re-runs the
# stamp recipe; cmp -s then decides whether the content actually changed.
# If the content has changed and a stamp already exists, the current
# BUILD_DIR is saved as BUILD_DIR.bak (overwriting any previous backup)
# before a fresh configure proceeds.
__SPC_CALLER_MAKEFILE := $(firstword $(MAKEFILE_LIST))
$(__SPC_STAMP): $(__SPC_CALLER_MAKEFILE) | $(BUILD_DIR)
	@printf 'SMARTNIC_ROOT=%s\nCORE_BUILD_REF=%s\nAPP_BUILD_REF=%s\nAPP_SRC_DIR=%s\nP4_IGR_FILE=%s\nP4_EGR_FILE=%s\nXILINX_VIVADO__VERSION=%s\n' \
	    "$(__SPC_SMARTNIC_ROOT)" "$(CORE_BUILD_REF)" "$(APP_BUILD_REF)" "$(__SPC_APP_SRC_DIR)" \
	    "$(P4_IGR_FILE)" "$(P4_EGR_FILE)" "$(XILINX_VIVADO__VERSION)" \
	    > $(__SPC_STAMP_TMP)
	@if ! cmp -s $(__SPC_STAMP_TMP) $@ 2>/dev/null; then \
	    if [ -e $@ ]; then \
	        echo ""; \
	        echo "Build configuration has changed."; \
	        echo "Saving $(BUILD_DIR) to $(CURDIR)/build/$(BOARD).bak ..."; \
	        rm -rf $(CURDIR)/build/$(BOARD).bak; \
	        mv $(BUILD_DIR) $(CURDIR)/build/$(BOARD).bak; \
	        cp -p $@ $(CURDIR)/build/$(BOARD).bak.config; \
	        mkdir -p $(BUILD_DIR); \
	        cp $(__SPC_STAMP_TMP) $@; \
	        rm -f $(__SPC_STAMP_TMP); \
	        echo "The previous build can be restored with: make restore"; \
	        echo ""; \
	        exit 1; \
	    fi; \
	    cp $(__SPC_STAMP_TMP) $@; \
	fi
	@rm -f $(__SPC_STAMP_TMP)

$(BUILD_DIR):
	@mkdir -p $@

# -----------------------------------------------
# Configure target
#
# Refresh generated targets when this include or the configuration changes.
# The stamp records BOARD, CORE_BUILD_REF, APP_BUILD_REF, APP_SRC_DIR,
# SMARTNIC_ROOT, and Vivado version. Generated files are rewritten when
# reconfiguration occurs; existing implementation outputs are preserved.
# -----------------------------------------------
$(__SPC_CONFIGURED): $(__SPC_STAMP) $(__SPC_SMARTNIC_ROOT)/scripts/Makefiles/shell_proj_config.mk | $(__SPC_COMP_DIR)
	@echo "Configuring shell build at $(BUILD_DIR) ..."
	@# --- build/config.mk ---
	@echo "# Autogenerated by shell_proj_config.mk — do not edit"            >  $(BUILD_DIR)/config.mk
	@echo "SMARTNIC_ROOT := $(__SPC_SMARTNIC_ROOT)"                          >> $(BUILD_DIR)/config.mk
	@echo "LIB_ROOT      := $(__SPC_SMARTNIC_ROOT)/esnet-fpga-library"      >> $(BUILD_DIR)/config.mk
	@echo "include \$$(LIB_ROOT)/paths.mk"                                   >> $(BUILD_DIR)/config.mk
	@echo "include $(__SPC_SMARTNIC_ROOT)/paths.mk"                          >> $(BUILD_DIR)/config.mk
	@echo "CFG_ROOT      := $(__SPC_SMARTNIC_ROOT)/cfg"                     >> $(BUILD_DIR)/config.mk
	@echo "OUTPUT_ROOT   := $(abspath $(__SPC_BUILD_OUT_DIR))"              >> $(BUILD_DIR)/config.mk
	@echo "include \$$(SCRIPTS_ROOT)/Makefiles/proj_config_base.mk"          >> $(BUILD_DIR)/config.mk
	@# --- build/src/Makefile ---
	@cp $(SCRIPTS_ROOT)/Makefiles/templates/lib.mk $(__SPC_BUILD_SRC_DIR)/Makefile
	@# --- build/src/config.mk ---
	@cp $(SCRIPTS_ROOT)/Makefiles/templates/lib_config.mk $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<path-to-proj-root>|$(abspath $(BUILD_DIR))|'                $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<library-name>|ESnet SmartNIC Shell Build|'                  $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<library-desc>|Shell build library|'                         $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<libraries>|$(SMARTNIC_LIB_NAME)=$(__SPC_SMARTNIC_ROOT)/src|' $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<common-lib-name>|common@$(SMARTNIC_LIB_NAME)|'              $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<custom-env-setup>|BOARD ?= $(BOARD)$(if $(__SPC_APP_SRC_DIR),\nSRC_ROOT := $(__SPC_APP_SRC_DIR),)|' $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<output-subdir>||'                                           $(__SPC_BUILD_SRC_DIR)/config.mk
	@sed -i 's|<lib-env>|\\\n\tBOARD=$$(BOARD)\\\n\tSMARTNIC_ROOT=$(__SPC_SMARTNIC_ROOT)\\\n\tLIB_ROOT=$(LIB_ROOT)\\\n\tSCRIPTS_ROOT=$(SCRIPTS_ROOT)\\\n\tREGIO_ROOT=$(REGIO_ROOT)\\\n\tOUTPUT_ROOT=$(abspath $(__SPC_BUILD_OUT_DIR))\\\n\tOUTPUT_SUBDIR=\\\n\tP4_IGR_FILE=$(P4_IGR_FILE)\\\n\tP4_EGR_FILE=$(P4_EGR_FILE)|g' $(__SPC_BUILD_SRC_DIR)/config.mk
	@# --- build/src/esnet_smartnic/config.mk ---
	@cp $(SCRIPTS_ROOT)/Makefiles/templates/component_config.mk $(__SPC_ESNET_DIR)/config.mk
	@# --- build/src/esnet_smartnic/build/Makefile ---
	@echo "# Autogenerated by shell_proj_config.mk — do not edit"                >  $(__SPC_COMP_DIR)/Makefile
	@echo "all: image"                                                           >> $(__SPC_COMP_DIR)/Makefile
	@echo ".PHONY: all"                                                          >> $(__SPC_COMP_DIR)/Makefile
	@echo ""                                                                     >> $(__SPC_COMP_DIR)/Makefile
	@echo "COMPONENT_ROOT := .."                                                 >> $(__SPC_COMP_DIR)/Makefile
	@echo "include \$$(COMPONENT_ROOT)/config.mk"                               >> $(__SPC_COMP_DIR)/Makefile
	@echo ""                                                                     >> $(__SPC_COMP_DIR)/Makefile
	@echo "TOP            := esnet_smartnic"                                     >> $(__SPC_COMP_DIR)/Makefile
	@echo "SMARTNIC_ROOT  := $(__SPC_SMARTNIC_ROOT)"                            >> $(__SPC_COMP_DIR)/Makefile
	@echo "BOARD          := $(BOARD)"                                           >> $(__SPC_COMP_DIR)/Makefile
	@echo "CORE_BUILD_REF := $(CORE_BUILD_REF)$(__SPC_LIB_SUFFIX)"             >> $(__SPC_COMP_DIR)/Makefile
	@echo "APP_BUILD_REF  := $(APP_BUILD_REF)"                                 >> $(__SPC_COMP_DIR)/Makefile
	@echo "APP_REGIO_REF  := $(APP_REGIO_REF)"                                >> $(__SPC_COMP_DIR)/Makefile
	@echo "P4_IGR_FILE   := $(P4_IGR_FILE)"                                   >> $(__SPC_COMP_DIR)/Makefile
	@echo "P4_EGR_FILE   := $(P4_EGR_FILE)"                                   >> $(__SPC_COMP_DIR)/Makefile
	@echo "SMARTNIC_LIB_NAME := $(SMARTNIC_LIB_NAME)"                          >> $(__SPC_COMP_DIR)/Makefile
	@echo "CORE_CELL_DCPS := $(__SPC_CORE_CELL_DCPS)"                         >> $(__SPC_COMP_DIR)/Makefile
	@echo "APP_CELL_DCPS  := $(__SPC_APP_CELL_DCPS)"                          >> $(__SPC_COMP_DIR)/Makefile
	@echo ""                                                                     >> $(__SPC_COMP_DIR)/Makefile
	@echo "include $(__SPC_SMARTNIC_ROOT)/scripts/Makefiles/shell_build.mk"     >> $(__SPC_COMP_DIR)/Makefile
	@echo ""                                                                     >> $(__SPC_COMP_DIR)/Makefile
	@echo "build:       .shell_build"                                            >> $(__SPC_COMP_DIR)/Makefile
	@echo "build_clean: .shell_build_clean"                                      >> $(__SPC_COMP_DIR)/Makefile
	@echo "image:       .shell_build_image"                                      >> $(__SPC_COMP_DIR)/Makefile
	@echo "regio:       .shell_build_regio"                                      >> $(__SPC_COMP_DIR)/Makefile
	@echo "info:        .shell_build_info"                                       >> $(__SPC_COMP_DIR)/Makefile
	@echo "hwapi:       .shell_build_hwapi"                                      >> $(__SPC_COMP_DIR)/Makefile
	@echo "p4_driver:   .shell_build_p4_driver"                                  >> $(__SPC_COMP_DIR)/Makefile
	@echo ".PHONY: build build_clean image regio info hwapi p4_driver"           >> $(__SPC_COMP_DIR)/Makefile
	@touch $@
	@echo "Done."

$(__SPC_COMP_DIR): | $(__SPC_BUILD_SRC_DIR) $(__SPC_ESNET_DIR)
	@mkdir -p $@

$(__SPC_BUILD_SRC_DIR) $(__SPC_ESNET_DIR):
	@mkdir -p $@

.configure: $(__SPC_CONFIGURED)
.PHONY: .configure

# -----------------------------------------------
# Convenience: forward targets through the library dispatch.
# -----------------------------------------------
SMARTNIC_BUILD_CMD = $(MAKE) -s -C $(__SPC_BUILD_SRC_DIR) \
    COMPONENT=esnet_smartnic.build BOARD=$(BOARD) BUILD_ID=$(BUILD_ID) \
    SHELL_VPD_APPLICATION_ID=$(SHELL_PACKAGE_APP_NAME)

# Image export and packaging invoke the generated component directly because
# these goals are not library dispatch operations.
SMARTNIC_COMP_CMD = $(MAKE) -s -C $(__SPC_COMP_DIR) \
    BOARD=$(BOARD) BUILD_ID=$(BUILD_ID) \
    SHELL_VPD_APPLICATION_ID=$(SHELL_PACKAGE_APP_NAME)

.shell_proj_build: $(__SPC_CONFIGURED)
	@$(SMARTNIC_BUILD_CMD) build
.PHONY: .shell_proj_build

.shell_proj_build_clean: $(__SPC_CONFIGURED)
	@$(SMARTNIC_COMP_CMD) build_clean
.PHONY: .shell_proj_build_clean

.shell_proj_image: $(__SPC_CONFIGURED)
	@python3 $(SCRIPTS_ROOT)/run_logged.py --log $(BUILD_DIR)/validation-inputs/image.log -- $(SMARTNIC_COMP_CMD) image
.PHONY: .shell_proj_image

.shell_proj_regio: $(__SPC_CONFIGURED)
	@python3 $(SCRIPTS_ROOT)/run_logged.py --log $(BUILD_DIR)/validation-inputs/reg_package.log -- $(SMARTNIC_COMP_CMD) regio
.PHONY: .shell_proj_regio

.shell_proj_info: $(__SPC_CONFIGURED)
	@$(SMARTNIC_BUILD_CMD) info
.PHONY: .shell_proj_info

.shell_proj_hwapi:
	@[ -d "$(__SPC_COMP_DIR)" ] || \
	    { \
	        echo "Error: project not configured — run 'make build' first."; \
	        exit 1; \
	    }
	@$(SMARTNIC_COMP_CMD) hwapi SHELL_HWAPI_DIR=$(SHELL_HWAPI_DIR)
	@python3 $(SMARTNIC_ROOT)/scripts/package_hw_tests.py \
	    --test-root $(SMARTNIC_ROOT)/test --output $(SHELL_HW_TEST_FILE) --app $(SHELL_TEST_SUITE)
.PHONY: .shell_proj_hwapi

# Local equivalent of the firmware-facing GitLab artifact archive.
SHELL_HWAPI_DIR ?= $(__SPC_BUILD_OUT_DIR)/esnet_smartnic/build/hwapi
SHELL_PACKAGE_DIR ?= $(CURDIR)/artifacts
SHELL_PACKAGE_VERSION ?= $(or $(BUILD_ID),0)
SHELL_PACKAGE_APP_NAME ?= $(notdir $(CURDIR))
SHELL_TEST_SUITE ?= $(SHELL_PACKAGE_APP_NAME)
SHELL_HW_TEST_FILE ?= $(BUILD_DIR)/robot-framework-test.tar.bz2
SHELL_PACKAGE_FILE := $(SHELL_PACKAGE_DIR)/artifacts.$(BOARD).$(SHELL_PACKAGE_APP_NAME).$(SHELL_PACKAGE_VERSION).zip

.shell_proj_package: .shell_proj_hwapi
	@python3 $(SMARTNIC_ROOT)/scripts/package_hwapi.py \
	    --hwapi-dir $(SHELL_HWAPI_DIR) --output $(SHELL_PACKAGE_FILE) --board $(BOARD) \
	    --tests $(SHELL_HW_TEST_FILE)
.PHONY: .shell_proj_package

.shell_proj_p4_driver: $(__SPC_CONFIGURED)
	@python3 $(SCRIPTS_ROOT)/run_logged.py --log $(BUILD_DIR)/validation-inputs/p4_driver.log -- $(SMARTNIC_COMP_CMD) p4_driver
.PHONY: .shell_proj_p4_driver

# -----------------------------------------------
# Clean
# -----------------------------------------------
.shell_proj_clean:
	@echo "Cleaning shell build at $(BUILD_DIR) ..."
	@rm -rf $(BUILD_DIR)
	@rm -f $(__SPC_STAMP) $(__SPC_STAMP_TMP)
	@echo "Done."
.PHONY: .shell_proj_clean

.shell_proj_restore:
	@if [ ! -d $(CURDIR)/build/$(BOARD).bak ]; then \
	    echo "Error: no backup found at $(CURDIR)/build/$(BOARD).bak"; exit 1; \
	fi
	@echo "Restoring $(CURDIR)/build/$(BOARD).bak to $(BUILD_DIR) ..."
	@rm -rf $(BUILD_DIR)
	@mv $(CURDIR)/build/$(BOARD).bak $(BUILD_DIR)
	@[ -f $(CURDIR)/build/$(BOARD).bak.config ] && mv $(CURDIR)/build/$(BOARD).bak.config $(__SPC_STAMP) || true
	@touch $(__SPC_CONFIGURED)
	@echo "Done."
.PHONY: .shell_proj_restore

.shell_proj_clean_all:
	@echo "Cleaning all shell build directories under $(CURDIR)/build ..."
	@rm -rf $(CURDIR)/build
	@echo "Done."
.PHONY: .shell_proj_clean_all

# Shell-specific paths and waiver scopes; validation itself is library-owned.
VALIDATION_NAME ?= $(BOARD).$(notdir $(CURDIR))
VALIDATION_DIR ?= $(BUILD_DIR)/validation
VALIDATION_TOP ?= $(if $(filter $(BOARD),au55c au280 au250),esnet_shell,esnet_smartnic)
VALIDATION_CHECKPOINT ?= $(__SPC_BUILD_OUT_DIR)/esnet_smartnic/build/$(VALIDATION_TOP).route_opt.dcp
VALIDATION_INPUTS ?= $(wildcard $(foreach phase,synth link opt place place_opt route,$(__SPC_BUILD_OUT_DIR)/esnet_smartnic/build/$(VALIDATION_TOP).$(phase).dcp))
VALIDATION_LOGS ?=
VALIDATION_TRANSCRIPTS ?= image=$(BUILD_DIR)/validation-inputs/image.log reg_package=$(BUILD_DIR)/validation-inputs/reg_package.log p4_driver=$(BUILD_DIR)/validation-inputs/p4_driver.log ip=$(SMARTNIC_ROOT)/examples/esnet_shell/build/$(BOARD)/out/validation-inputs/ip.log
VALIDATION_LOG_ROOTS ?= products=$(__SPC_BUILD_OUT_DIR) shell_ip=$(SMARTNIC_ROOT)/examples/esnet_shell/build/$(BOARD)/out
VALIDATION_ARCH := $(if $(filter $(BOARD),au55c au280 au250),usplus,versal)
# Inspect generated IP checkpoints, including when they were restored from cache.
VALIDATION_WAIVER_INPUTS ?= $(if $(filter usplus,$(VALIDATION_ARCH)),\
    $(foreach n,0 1,cmac_$(n)=$(__SPC_BUILD_OUT_DIR)/smartnic/xilinx/cmac/ip/xilinx_cmac_$(n)/xilinx_cmac_$(n).dcp))
VALIDATION_WAIVER_DIRS ?= $(SMARTNIC_ROOT)/cfg/validation $(CURDIR)/validation
VALIDATION_WAIVER_SETS ?= common $(VALIDATION_ARCH) $(BOARD) $(VALIDATION_NAME)
VALIDATION_WAIVER_REFS ?= \
    fifo_core=$(LIB_ROOT)/src/fifo/build/fifo_core/waivers.xdc \
    sync_ctr=$(LIB_ROOT)/src/sync/build/sync_ctr/waivers.xdc \
    sync_bus=$(LIB_ROOT)/src/sync/build/sync_bus/waivers.xdc \
    $(if $(filter versal,$(VALIDATION_ARCH)),\
    xilinx_aved=$(SMARTNIC_ROOT)/src/xilinx/alveo/versal/bd/xilinx_aved.waivers.xdc) \
    $(if $(filter usplus,$(VALIDATION_ARCH)),\
    xilinx_alveo_usplus_axil_ila=$(SMARTNIC_ROOT)/src/xilinx/alveo/usplus/ip/xilinx_alveo_usplus_axil_ila.waivers.xdc \
    ltlib_v1_0_3_all_typeA=$(SMARTNIC_ROOT)/src/xilinx/alveo/usplus/ip/ltlib_v1_0_3_all_typeA.waivers.xdc \
    xilinx_alveo_usplus_qdma=$(SMARTNIC_ROOT)/src/xilinx/alveo/usplus/ip/xilinx_alveo_usplus_qdma.waivers.xdc \
    dbg_hub=$(SMARTNIC_ROOT)/src/xilinx/alveo/usplus/ip/dbg_hub.waivers.xdc)
include $(SCRIPTS_ROOT)/Makefiles/vivado_validate.mk
