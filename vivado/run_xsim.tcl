set script_dir [file dirname [file normalize [info script]]]
set root [file normalize [file join $script_dir ".."]]
cd $root

if {![file exists "mem/image.mem"]} {
    error "Missing mem/*.mem files. Run: python tools/gen_demo_model.py"
}

proc require_log_pass {log_file pass_token} {
    set fd [open $log_file r]
    set text [read $fd]
    close $fd
    if {[string first "TB_FAIL" $text] >= 0} {
        error "Simulation failure marker found in $log_file"
    }
    if {[string first $pass_token $text] < 0} {
        error "Missing $pass_token in $log_file"
    }
}

set files [list \
    rtl/conv1_kernel3_mac.v \
    rtl/conv1_kernel9_mac.v \
    rtl/conv2_channel8_mac.v \
    rtl/fc_systolic4_mac.v \
    rtl/fc_systolic10_mac.v \
    rtl/mnist_cnn_core.v \
    rtl/uart_rx.v \
    rtl/uart_image_loader.v \
    rtl/uart_tx.v \
    rtl/result_uart_tx.v \
    rtl/button_debounce.v \
    rtl/sevenseg_status.v \
    rtl/sevenseg_digit.v \
    rtl/mnist_cnn_top.v \
    sim/tb_mnist_cnn_core.v \
    sim/tb_uart_image_loader.v \
    sim/tb_result_uart_tx.v \
    sim/tb_sevenseg_status.v \
    sim/tb_button_debounce.v \
    sim/tb_mnist_cnn_top_uart.v \
    sim/tb_mnist_cnn_top_uart_recovery.v \
    sim/tb_mnist_cnn_top_manual_start.v \
]

exec xvlog --incr --relax {*}$files
exec xelab --incr --debug typical --relax tb_mnist_cnn_core -s tb_mnist_cnn_core
exec xsim tb_mnist_cnn_core -log xsim_core.log -runall
require_log_pass xsim_core.log TB_PASS
exec xelab --incr --debug typical --relax tb_uart_image_loader -s tb_uart_image_loader
exec xsim tb_uart_image_loader -log xsim_uart_image_loader.log -runall
require_log_pass xsim_uart_image_loader.log UART_LOADER_PASS
exec xelab --incr --debug typical --relax tb_result_uart_tx -s tb_result_uart_tx
exec xsim tb_result_uart_tx -log xsim_result_uart_tx.log -runall
require_log_pass xsim_result_uart_tx.log RESULT_UART_TX_PASS
exec xelab --incr --debug typical --relax tb_sevenseg_status -s tb_sevenseg_status
exec xsim tb_sevenseg_status -log xsim_sevenseg_status.log -runall
require_log_pass xsim_sevenseg_status.log SEVENSEG_STATUS_PASS
exec xelab --incr --debug typical --relax tb_button_debounce -s tb_button_debounce
exec xsim tb_button_debounce -log xsim_button_debounce.log -runall
require_log_pass xsim_button_debounce.log BUTTON_DEBOUNCE_PASS
exec xelab --incr --debug typical --relax tb_mnist_cnn_top_uart -s tb_mnist_cnn_top_uart
exec xsim tb_mnist_cnn_top_uart -log xsim_top_uart.log -runall
require_log_pass xsim_top_uart.log TOP_UART_E2E_PASS
exec xelab --incr --debug typical --relax tb_mnist_cnn_top_uart_recovery -s tb_mnist_cnn_top_uart_recovery
exec xsim tb_mnist_cnn_top_uart_recovery -log xsim_top_uart_recovery.log -runall
require_log_pass xsim_top_uart_recovery.log TOP_UART_RECOVERY_PASS
exec xelab --incr --debug typical --relax tb_mnist_cnn_top_manual_start -s tb_mnist_cnn_top_manual_start
exec xsim tb_mnist_cnn_top_manual_start -log xsim_top_manual_start.log -runall
require_log_pass xsim_top_manual_start.log TOP_MANUAL_START_PASS
quit
