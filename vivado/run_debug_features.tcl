set script_dir [file dirname [file normalize [info script]]]
set root [file normalize [file join $script_dir ".."]]
cd $root

set files [list \
    rtl/conv1_kernel3_mac.v \
    rtl/conv1_kernel9_mac.v \
    rtl/conv2_channel8_mac.v \
    rtl/fc_systolic4_mac.v \
    rtl/fc_systolic10_mac.v \
    rtl/mnist_cnn_core.v \
    rtl/uart_image_loader.v \
    sim/tb_mnist_cnn_debug.v \
]

exec xvlog --incr --relax {*}$files
exec xelab --incr --debug typical --relax tb_mnist_cnn_debug -s dbg
exec xsim dbg -log xsim_debug_features.log -runall
quit
