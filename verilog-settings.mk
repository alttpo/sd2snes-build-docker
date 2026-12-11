HOST = LINUX

# Quartus Prime Lite 24.1std as installed by the Dockerfile.
# The bin/ wrapper scripts set up the library environment for the tools.
INTEL_BIN = /opt/altera_lite/24.1std/quartus/bin

# Xilinx ISE (mk2 only) is not installed in the container.
XILINX_HOME = /opt/Xilinx/14.7/ISE_DS
XILINX_BIN = $(XILINX_HOME)/ISE/bin/lin64
XILINX_PATHS = ISE/bin/lin64 ISE/lib/lin64 PlanAhead/bin EDK/bin/lin64 EDK/lib/lin64

# specify number of concurrent SmartXPlorer runs
XPLORER_CPUS = 8
XPLORER_PARAMS  = -sf currentProps.stratfile -host_list hostlistfile.txt
XPLORER_PARAMS += -max_runs 99 -best_n_runs 1
