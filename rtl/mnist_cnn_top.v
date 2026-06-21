`timescale 1ns/1ps

module mnist_cnn_top #(
    parameter CLKS_PER_BIT    = 868,
    parameter AUTO_START_ON_IMAGE = 1,
    parameter START_DEBOUNCE_CYCLES = 1000000,
    parameter IMAGE_MEM_FILE  = "mem/image.mem",
    parameter W1_MEM_FILE     = "mem/w1.mem",
    parameter B1_MEM_FILE     = "mem/b1.mem",
    parameter W2_MEM_FILE     = "mem/w2.mem",
    parameter B2_MEM_FILE     = "mem/b2.mem",
    parameter WFC_MEM_FILE    = "mem/wfc.mem",
    parameter BFC_MEM_FILE    = "mem/bfc.mem"
)(
    input        clk,
    input        rst,
    input        start_btn,
    input        uart_rx_pin,
    output       uart_tx_pin,
    output [6:0] seg,
    output       seg_dp,
    output [7:0] anode,
    output [7:0] led
);

    wire rx_valid;
    wire [7:0] rx_data;
    wire load_we;
    wire [9:0] load_addr;
    wire [7:0] load_data;
    wire image_loaded;
    wire checksum_error;
    wire core_busy;
    wire core_done;
    wire [3:0] predicted_digit;
    wire [31:0] core_cycle_count;
    wire [31:0] core_conv1_cycle_count;
    wire [31:0] core_conv2_cycle_count;
    wire [31:0] core_fc_cycle_count;

    reg run_request;
    reg auto_run_pending;
    reg image_loaded_seen;
    reg done_seen;

    wire start_level;
    wire start_pulse;

    button_debounce #(
        .STABLE_CYCLES(START_DEBOUNCE_CYCLES)
    ) start_button_inst (
        .clk(clk),
        .rst(rst),
        .noisy(start_btn),
        .level(start_level),
        .pressed_pulse(start_pulse)
    );

    always @(posedge clk) begin
        if (rst) begin
            run_request <= 1'b0;
            auto_run_pending <= 1'b0;
            image_loaded_seen <= 1'b0;
            done_seen <= 1'b0;
        end else begin
            if (AUTO_START_ON_IMAGE && image_loaded) begin
                auto_run_pending <= 1'b1;
            end
            if (image_loaded) begin
                image_loaded_seen <= 1'b1;
            end

            if ((start_pulse || auto_run_pending || (AUTO_START_ON_IMAGE && image_loaded)) && !core_busy) begin
                run_request <= 1'b1;
                auto_run_pending <= 1'b0;
                done_seen <= 1'b0;
            end else begin
                run_request <= 1'b0;
            end

            if (core_done) begin
                done_seen <= 1'b1;
            end
        end
    end

    uart_rx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) uart_rx_inst (
        .clk(clk),
        .rst(rst),
        .rx(uart_rx_pin),
        .data_valid(rx_valid),
        .data(rx_data)
    );

    uart_image_loader image_loader_inst (
        .clk(clk),
        .rst(rst),
        .rx_valid(rx_valid),
        .rx_data(rx_data),
        .load_we(load_we),
        .load_addr(load_addr),
        .load_data(load_data),
        .image_loaded(image_loaded),
        .checksum_error(checksum_error)
    );

    mnist_cnn_core #(
        .IMAGE_MEM_FILE(IMAGE_MEM_FILE),
        .W1_MEM_FILE(W1_MEM_FILE),
        .B1_MEM_FILE(B1_MEM_FILE),
        .W2_MEM_FILE(W2_MEM_FILE),
        .B2_MEM_FILE(B2_MEM_FILE),
        .WFC_MEM_FILE(WFC_MEM_FILE),
        .BFC_MEM_FILE(BFC_MEM_FILE)
    ) core_inst (
        .clk(clk),
        .rst(rst),
        .start(run_request),
        .load_we(load_we),
        .load_addr(load_addr),
        .load_data(load_data),
        .busy(core_busy),
        .done(core_done),
        .predicted_digit(predicted_digit),
        .cycle_count(core_cycle_count),
        .conv1_cycle_count(core_conv1_cycle_count),
        .conv2_cycle_count(core_conv2_cycle_count),
        .fc_cycle_count(core_fc_cycle_count)
    );

    wire tx_busy;
    wire tx_start;
    wire [7:0] tx_data;

    result_uart_tx result_tx_inst (
        .clk(clk),
        .rst(rst),
        .result_valid(core_done),
        .digit(predicted_digit),
        .cycle_count(core_cycle_count),
        .conv1_cycle_count(core_conv1_cycle_count),
        .conv2_cycle_count(core_conv2_cycle_count),
        .fc_cycle_count(core_fc_cycle_count),
        .uart_busy(tx_busy),
        .uart_start(tx_start),
        .uart_data(tx_data)
    );

    uart_tx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) uart_tx_inst (
        .clk(clk),
        .rst(rst),
        .start(tx_start),
        .data(tx_data),
        .tx(uart_tx_pin),
        .busy(tx_busy)
    );

    sevenseg_status sevenseg_inst (
        .clk(clk),
        .rst(rst),
        .result_valid(core_done),
        .digit(predicted_digit),
        .cycle_count(core_cycle_count),
        .busy(core_busy),
        .image_loaded(image_loaded),
        .checksum_error(checksum_error),
        .seg(seg),
        .dp(seg_dp),
        .anode(anode)
    );

    assign led[0] = image_loaded_seen;
    assign led[1] = core_busy;
    assign led[2] = done_seen;
    assign led[3] = checksum_error;
    assign led[7:4] = predicted_digit;

endmodule
