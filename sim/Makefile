.PHONY: sim unit clean

unit:
	cd .. && iverilog -o sim/tb_axil_addr_decode.vvp rtl/axil_addr_decode.v tb/tb_axil_addr_decode.v && vvp sim/tb_axil_addr_decode.vvp
	cd .. && iverilog -o sim/tb_rr_arbiter2.vvp rtl/rr_arbiter2.v tb/tb_rr_arbiter2.v && vvp sim/tb_rr_arbiter2.vvp
	cd .. && iverilog -o sim/tb_axil_write_slave_port.vvp rtl/rr_arbiter2.v rtl/axil_write_slave_port.v rtl/axil_ram_slave.v tb/tb_axil_write_slave_port.v && vvp sim/tb_axil_write_slave_port.vvp
	cd .. && iverilog -o sim/tb_axil_read_slave_port.vvp rtl/rr_arbiter2.v rtl/axil_read_slave_port.v rtl/axil_ram_slave.v tb/tb_axil_read_slave_port.v && vvp sim/tb_axil_read_slave_port.vvp
	cd .. && iverilog -o sim/tb_axil_decerr_responder.vvp rtl/axil_decerr_responder.v tb/tb_axil_decerr_responder.v && vvp sim/tb_axil_decerr_responder.vvp

RTL := rtl/axil_addr_decode.v rtl/rr_arbiter2.v rtl/axil_write_slave_port.v rtl/axil_read_slave_port.v rtl/axil_decerr_responder.v rtl/axil_ram_slave.v rtl/axi4lite_crossbar.v

sim: unit
	cd .. && iverilog -o sim/tb_axi4lite_crossbar.vvp $(RTL) tb/tb_axi4lite_crossbar.v && vvp sim/tb_axi4lite_crossbar.vvp

clean:
	rm -f *.vvp
