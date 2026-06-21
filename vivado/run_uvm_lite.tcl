set script_dir [file dirname [file normalize [info script]]]
set root [file normalize [file join $script_dir ".."]]
cd $root

exec xvlog -sv --incr --relax rtl/uart_image_loader.v sim/tb_uart_image_loader_uvm_lite.sv
exec xelab --incr --debug typical --relax tb_uart_image_loader_uvm_lite -s tb_uart_image_loader_uvm_lite
exec xsim tb_uart_image_loader_uvm_lite -log xsim_uvm_lite.log -runall
quit
