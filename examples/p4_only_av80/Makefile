# p4_only example build

.DEFAULT_GOAL := image

SMARTNIC_ROOT  := $(abspath ../..)
BOARD          ?= av80
SHELL_TEST_SUITE ?= p4_only
CORE_BUILD_REF ?= smartnic.core.build
APP_BUILD_REF  ?= smartnic_app.p4_only.build
APP_REGIO_REF  ?= smartnic_app.p4_only.regio
APP_SRC_DIR    ?= $(SMARTNIC_ROOT)/src
P4_IGR_FILE    ?= $(CURDIR)/p4/p4_only.p4
#P4_EGR_FILE    ?= $(CURDIR)/p4/p4_multi_proc_egr.p4

include $(SMARTNIC_ROOT)/scripts/Makefiles/shell_proj_config.mk

config:
	@$(MAKE) -s -C "$(SMARTNIC_ROOT)" config APP_DIR="$(CURDIR)" BOARD="$(BOARD)" \
	    P4_IGR_FILE="$(P4_IGR_FILE)" P4_EGR_FILE="$(P4_EGR_FILE)"

build:       .shell_proj_build
image:       .shell_proj_image
reg_package: .shell_proj_regio
info:        .shell_proj_info
hwapi:       .shell_proj_hwapi
package:     .shell_proj_package
p4_driver:   .shell_proj_p4_driver
build_clean: .shell_proj_build_clean
clean:       .shell_proj_clean
clean_all:   .shell_proj_clean_all
restore:     .shell_proj_restore

.PHONY: config build image reg_package info hwapi package p4_driver build_clean clean clean_all restore
