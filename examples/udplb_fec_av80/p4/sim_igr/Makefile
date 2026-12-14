# ===========================================================================
# ESnet smartnic P4 simulation
# ===========================================================================

# ---------------------------------------------------------------------------
# Variables
# ---------------------------------------------------------------------------
# P4 source file. 
# Note that the build target creates a .json file (used by the P4 behavioral simulator)
# in the same directory as the P4 source file, which may be different from the Makefile
# directory.
P4_SOURCE = ../p4_multi_proc_igr.p4
P4_OBJECT = $(P4_SOURCE:.p4=.json)

# JSON object file as seen from $(P4BM_DIR)
P4_OBJECT_TEST = ../$(P4_OBJECT)

# Default testcase directory.  Assumes each test case is a subdir below the sim dir.
P4BM_DIR = test-fwd-p0

# Testcase directory list to use for p4bm simulation
# P4BM_DIRS = test-case1 test-case2 test-case3
P4BM_DIRS = test-fwd-p0

# Files within each testcase directory, as seen from within $(P4BM_DIR)
# Note that $(P4BM_OUTPUT_PCAP) and $(P4BM_OUTPUT_META) are
# implicitly named in $(P4BM_SCRIPT).
P4BM_SCRIPT         = cli_commands.txt
P4BM_LOGFILE_PREFIX = $(P4BM_SCRIPT)
P4BM_OUTPUT_PCAP    = packets_out.pcap
P4BM_OUTPUT_USER    = packets_out.user
P4BM_OUTPUT_META    = packets_out.meta
P4BM_OUTPUTS        = $(P4BM_LOGFILE_PREFIX)_cli.txt $(P4BM_LOGFILE_PREFIX)_model.txt \
                      $(P4BM_OUTPUT_META) $(P4BM_OUTPUT_PCAP) $(P4BM_OUTPUT_USER)

# Executable pathnames (particularly if they're not in $PATH)
RUN_P4BM_VITISNET = run-p4bm-vitisnet

# Vitisnetp4 uses C++ models to simulate the interface and functionality
# of extern blocks if needed by a P4 program.
EXTERN_DIR = user_externs
EXTERNS = $(wildcard $(EXTERN_DIR)/*.so)
# Comma-separated list of extern C++ object files as seen from $(P4BM_DIR)
EXTERN_SO_LIST_TEST = $(shell echo $(EXTERNS:%=../%) | tr ' ' ',')

# ---------------------------------------------------------------------------
# Targets
# ---------------------------------------------------------------------------
sim-all:
	for d in $(P4BM_DIRS); do $(MAKE) P4BM_DIR=$$d sim || exit 1; done

sim: build extern
# Make sure that $(P4BM_DIR)/$(P4BM_SCRIPT) exists (avoids issues if script is missing).
	(cd $(P4BM_DIR) && wc $(P4BM_SCRIPT) > /dev/null)
	(cd $(P4BM_DIR) && $(RUN_P4BM_VITISNET) -l $(P4BM_LOGFILE_PREFIX) \
           -j $(P4_OBJECT_TEST) -s $(P4BM_SCRIPT) -m $(EXTERN_SO_LIST_TEST))

build: $(P4_OBJECT)

ifneq ($(filter-out clean cleansim cleansim-all test test-all,$(or $(MAKECMDGOALS),build)),)
APP_DIR ?= $(abspath ../..)
P4BM_APP_CONFIG := $(APP_DIR)/.app/config.mk
ifeq ($(wildcard $(P4BM_APP_CONFIG)),)
$(error Run make -C "$(APP_DIR)" config before building or running the P4 behavioral model)
endif
include $(P4BM_APP_CONFIG)
include $(SCRIPTS_ROOT)/Makefiles/p4bm_compile.mk
endif

extern: $(P4_TOOLCHAIN_FILE)
	$(MAKE) -C $(EXTERN_DIR) P4C_VITISNET="$(P4C_VITISNET)" SCRIPTS_ROOT="$(SCRIPTS_ROOT)"

cleansim-all:
	for d in $(P4BM_DIRS); do $(MAKE) P4BM_DIR=$$d cleansim; done

cleansim:
	cd $(P4BM_DIR) && rm -f $(P4BM_OUTPUTS)

clean: cleansim-all
	rm -f $(P4_OBJECT)
	$(MAKE) -C $(EXTERN_DIR) clean

