.PHONY: sim unit bridge uvm-build uvm clean

unit:
	cd .. && iverilog -o sim/tb_axil_addr_decode.vvp rtl/axil_addr_decode.v tb/tb_axil_addr_decode.v && vvp sim/tb_axil_addr_decode.vvp
	cd .. && iverilog -o sim/tb_rr_arbiter2.vvp rtl/rr_arbiter2.v tb/tb_rr_arbiter2.v && vvp sim/tb_rr_arbiter2.vvp
	cd .. && iverilog -o sim/tb_axil_write_slave_port.vvp rtl/rr_arbiter2.v rtl/axil_write_slave_port.v rtl/axil_ram_slave.v tb/tb_axil_write_slave_port.v && vvp sim/tb_axil_write_slave_port.vvp
	cd .. && iverilog -o sim/tb_axil_read_slave_port.vvp rtl/rr_arbiter2.v rtl/axil_read_slave_port.v rtl/axil_ram_slave.v tb/tb_axil_read_slave_port.v && vvp sim/tb_axil_read_slave_port.vvp
	cd .. && iverilog -o sim/tb_axil_decerr_responder.vvp rtl/axil_decerr_responder.v tb/tb_axil_decerr_responder.v && vvp sim/tb_axil_decerr_responder.vvp

RTL := rtl/axil_addr_decode.v rtl/rr_arbiter2.v rtl/axil_write_slave_port.v rtl/axil_read_slave_port.v rtl/axil_decerr_responder.v rtl/axil_ram_slave.v rtl/axi4lite_crossbar.v

sim: unit
	cd .. && iverilog -o sim/tb_axi4lite_crossbar.vvp $(RTL) tb/tb_axi4lite_crossbar.v && vvp sim/tb_axi4lite_crossbar.vvp

# Optional: builds the S2 -> APB -> UART bridge against the real apb-uart
# RTL. Needs apb-uart cloned as a sibling of this repo (../apb-uart) --
# not part of `sim`/`unit` since this repo has to build standalone
# without that dependency.
APB_UART_RTL := ../apb-uart/rtl/apb_uart_top.v ../apb-uart/rtl/baud_gen.v ../apb-uart/rtl/uart_tx.v ../apb-uart/rtl/uart_rx.v

bridge:
	cd .. && iverilog -o sim/tb_axil_to_apb_bridge.vvp rtl/axil_to_apb_bridge.v $(APB_UART_RTL) tb/tb_axil_to_apb_bridge.v && vvp sim/tb_axil_to_apb_bridge.vvp

# UVM environment (tb/uvm/) against real Verilator + Accellera uvm-core.
# See tb/uvm_setup/ and docs/architecture.md for what patching that needs.
UVM_HOME := .uvm-core

uvm-build:
	cd .. && bash tb/uvm_setup/setup_uvm.sh
	cd .. && verilator --binary --timing --vpi -Wno-fatal -j 4 \
		+incdir+$(UVM_HOME)/src \
		+incdir+tb/uvm \
		$(UVM_HOME)/src/uvm_pkg.sv \
		$(RTL) \
		tb/uvm/axi4l_if.sv tb/uvm/axi4l_addr_map.sv tb/uvm/crossbar_pkg.sv tb/uvm/tb_top.sv \
		$(UVM_HOME)/src/dpi/uvm_dpi.cc $(UVM_HOME)/src/dpi/uvm_regex.cc $(UVM_HOME)/src/dpi/uvm_common.c \
		-CFLAGS "-I$(UVM_HOME)/src/dpi -Wno-everything" \
		--top-module tb_top -Mdir sim/uvm_obj_dir -o sim_uvm

# make uvm TEST=smoke_test
TEST ?= smoke_test
uvm: uvm-build
	cd .. && ./sim/uvm_obj_dir/sim_uvm +UVM_TESTNAME=$(TEST)

clean:
	rm -f *.vvp
	rm -rf uvm_obj_dir
