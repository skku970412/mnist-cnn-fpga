set script_dir [file dirname [file normalize [info script]]]
set root [file normalize [file join $script_dir ".."]]
set bit_file "$root/build/mnist_cnn_top.bit"

if {![file exists $bit_file]} {
    error "Missing bitstream: $bit_file. Run vivado/run_synth.tcl first."
}

open_hw_manager
connect_hw_server
open_hw_target

set devices [get_hw_devices xc7a100t*]
if {[llength $devices] == 0} {
    error "No xc7a100t hardware device found."
}

set dev [lindex $devices 0]
current_hw_device $dev
refresh_hw_device $dev
set_property PROGRAM.FILE $bit_file $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "PROGRAM_PASS $bit_file"
quit
