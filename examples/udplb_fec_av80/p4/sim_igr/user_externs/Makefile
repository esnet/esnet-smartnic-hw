# (c) Copyright 2019 Xilinx, Inc. All rights reserved.
#
# This file contains confidential and proprietary information
# of Xilinx, Inc. and is protected under U.S. and
# international copyright and other intellectual property
# laws.
#
# DISCLAIMER
# This disclaimer is not a license and does not grant any
# rights to the materials distributed herewith. Except as
# otherwise provided in a valid license issued to you by
# Xilinx, and to the maximum extent permitted by applicable
# law: (1) THESE MATERIALS ARE MADE AVAILABLE "AS IS" AND
# WITH ALL FAULTS, AND XILINX HEREBY DISCLAIMS ALL WARRANTIES
# AND CONDITIONS, EXPRESS, IMPLIED, OR STATUTORY, INCLUDING
# BUT NOT LIMITED TO WARRANTIES OF MERCHANTABILITY, NON-
# INFRINGEMENT, OR FITNESS FOR ANY PARTICULAR PURPOSE; and
# (2) Xilinx shall not be liable (whether in contract or tort,
# including negligence, or under any other theory of
# liability) for any loss or damage of any kind or nature
# related to, arising under or in connection with these
# materials, including for any direct, or any indirect,
# special, incidental, or consequential loss or damage
# (including loss of data, profits, goodwill, or any type of
# loss or damage suffered as a result of any action brought
# by a third party) even if such damage or loss was
# reasonably foreseeable or Xilinx had been advised of the
# possibility of the same.
#
# CRITICAL APPLICATIONS
# Xilinx products are not designed or intended to be fail-
# safe, or for use in any application requiring fail-safe
# performance, such as life-support or safety devices or
# systems, Class III medical devices, nuclear facilities,
# applications related to the deployment of airbags, or any
# other applications that could lead to death, personal
# injury, or severe property or environmental damage
# (individually and collectively, "Critical
# Applications"). Customer assumes the sole risk and
# liability of any use of Xilinx products in Critical
# Applications, subject only to applicable laws and
# regulations governing limitations on product liability.
#
# THIS COPYRIGHT NOTICE AND DISCLAIMER MUST BE RETAINED AS
# PART OF THIS FILE AT ALL TIMES.
################################################################################
#
# Vendor         : Xilinx
# Revision       : $Revision: #1 $
# Date           : $DateTime: 2021/07/28 10:14:48 $
# Last Author    : $Author: xbuild $
#
################################################################################
# Description : Basic makefile to compile user extern shared objects
#
################################################################################

# Environment variable required
ifndef XILINX_VIVADO
$(error XILINX_VIVADO is not set - please source settings64.[sh|csh] from your Vivado installation)
endif

# Specify the target architecture for finding files on a multiarch
# development system.  This probably shouldn't be hard-coded but at
# least it's factored into one place (we should probably retrieve this
# from the build host's compiler chain).
TARGET_ARCH=x86_64-linux-gnu

# Variables to simplify compilation command
EARLY_CXXFLAGS = -DBMLOG_DEBUG_ON -DBMLOG_TRACE_ON
INCLUDES = -isystem $(XILINX_VIVADO)/tps/lnx64/gcc-9.3.0/include \
			-I$(XILINX_HLS)/include \
			-I$(XILINX_VIVADO)/tps/boost_1_72_0 \
			-I$(XILINX_VIVADO)/examples/vitis_net_p4_examples/user_externs/include \
			-I$(XILINX_VIVADO)/examples/vitis_net_p4_examples/user_externs/include/spdlog \
			-I/usr/include/$(TARGET_ARCH)
LATE_CXXFLAGS = -Wall -Wextra -fPIC -pthread -g -O2 -B/usr/lib/$(TARGET_ARCH)

# For using the version of g++ distributed with vivado
export PATH := $(XILINX_VIVADO)/tps/lnx64/gcc-9.3.0/bin:$(PATH)
export PATH := $(XILINX_VIVADO)/tps/lnx64/binutils-2.44/bin:$(PATH)

# Which module we're building
EXTERN_SRCS=$(wildcard *.cpp)
EXTERN_SO=$(EXTERN_SRCS:.cpp=.so)

# Targets
all: $(EXTERN_SO)

P4_MODEL_DIR := ..
ifneq ($(filter-out clean,$(or $(MAKECMDGOALS),build)),)
APP_DIR ?= $(abspath ../../..)
P4BM_APP_CONFIG := $(APP_DIR)/.app/config.mk
ifeq ($(wildcard $(P4BM_APP_CONFIG)),)
$(error Run make -C "$(APP_DIR)" config before building or running the P4 behavioral model)
endif
include $(P4BM_APP_CONFIG)
include $(SCRIPTS_ROOT)/Makefiles/p4bm_compile.mk
endif

clean:
	rm -f $(EXTERN_SO)

%.so: %.cpp $(P4_TOOLCHAIN_FILE) Makefile
	g++ -shared $(EARLY_CXXFLAGS) $(INCLUDES) $(LATE_CXXFLAGS) $< -o $@
