set script_dir [file dirname [file normalize [info script]]]
set root [file normalize [file join $script_dir ".."]]
cd $root

if {![file exists "mem/image.mem"]} {
    error "Missing mem/*.mem files. Run: python tools/gen_demo_model.py"
}

set stage "D:/vivado_mnist_cnn_fpga_build_[pid]"
if {[file exists $stage]} {
    file delete -force $stage
}
file mkdir "$stage/rtl" "$stage/mem" "$stage/vivado" "$stage/reports"
foreach f [glob rtl/*.v] { file copy -force $f "$stage/rtl" }
foreach f [glob mem/*.mem] { file copy -force $f "$stage/mem" }
file copy -force vivado/nexys4ddr_minimal.xdc "$stage/vivado"

create_project -force mnist_cnn_build "$stage/mnist_cnn_build" -part xc7a100tcsg324-1
add_files [glob "$stage/rtl/*.v"]
add_files [glob "$stage/mem/*.mem"]
add_files -fileset constrs_1 "$stage/vivado/nexys4ddr_minimal.xdc"
set_property top mnist_cnn_top [get_filesets sources_1]
set_property generic [list \
    IMAGE_MEM_FILE=$stage/mem/image.mem \
    W1_MEM_FILE=$stage/mem/w1.mem \
    B1_MEM_FILE=$stage/mem/b1.mem \
    W2_MEM_FILE=$stage/mem/w2.mem \
    B2_MEM_FILE=$stage/mem/b2.mem \
    WFC_MEM_FILE=$stage/mem/wfc.mem \
    BFC_MEM_FILE=$stage/mem/bfc.mem \
] [get_filesets sources_1]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTH_STATUS=$synth_status"
if {[string match -nocase {*failed*} $synth_status]} { exit 1 }

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "IMPL_STATUS=$impl_status"
if {[string match -nocase {*failed*} $impl_status]} { exit 2 }

open_run impl_1
file mkdir "$root/build/reports"
report_utilization -file "$root/build/reports/impl_utilization.rpt"
report_timing_summary -file "$root/build/reports/impl_timing_summary.rpt"
report_drc -file "$root/build/reports/impl_drc.rpt"
file copy -force "$stage/mnist_cnn_build/mnist_cnn_build.runs/impl_1/mnist_cnn_top.bit" "$root/build/mnist_cnn_top.bit"
quit
