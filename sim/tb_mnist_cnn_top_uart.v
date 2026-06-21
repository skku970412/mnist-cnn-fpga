`timescale 1ns/1ps

module tb_mnist_cnn_top_uart;
    localparam CLKS_PER_BIT = 16;
    localparam IMG_SIZE = 784;
    localparam RESP_LEN = 56;

    reg clk = 1'b0;
    reg rst = 1'b1;
    reg start_btn = 1'b0;
    reg uart_rx_pin = 1'b1;
    wire uart_tx_pin;
    wire [6:0] seg;
    wire seg_dp;
    wire [7:0] anode;
    wire [7:0] led;

    reg [7:0] image_mem [0:IMG_SIZE-1];
    reg [7:0] observed [0:RESP_LEN-1];
    reg [7:0] expected [0:RESP_LEN-1];
    integer i;
    reg [7:0] checksum;

    always #5 clk = ~clk;

    mnist_cnn_top #(
        .CLKS_PER_BIT(CLKS_PER_BIT),
        .AUTO_START_ON_IMAGE(1),
        .IMAGE_MEM_FILE("mem/image.mem"),
        .W1_MEM_FILE("mem/w1.mem"),
        .B1_MEM_FILE("mem/b1.mem"),
        .W2_MEM_FILE("mem/w2.mem"),
        .B2_MEM_FILE("mem/b2.mem"),
        .WFC_MEM_FILE("mem/wfc.mem"),
        .BFC_MEM_FILE("mem/bfc.mem")
    ) dut (
        .clk(clk),
        .rst(rst),
        .start_btn(start_btn),
        .uart_rx_pin(uart_rx_pin),
        .uart_tx_pin(uart_tx_pin),
        .seg(seg),
        .seg_dp(seg_dp),
        .anode(anode),
        .led(led)
    );

    task send_uart_byte;
        input [7:0] value;
        integer bit_idx;
        begin
            uart_rx_pin = 1'b0;
            repeat (CLKS_PER_BIT) @(posedge clk);
            for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
                uart_rx_pin = value[bit_idx];
                repeat (CLKS_PER_BIT) @(posedge clk);
            end
            uart_rx_pin = 1'b1;
            repeat (CLKS_PER_BIT) @(posedge clk);
        end
    endtask

    task recv_uart_byte;
        output [7:0] value;
        integer bit_idx;
        begin
            @(negedge uart_tx_pin);
            repeat (CLKS_PER_BIT + (CLKS_PER_BIT / 2)) @(posedge clk);
            for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
                value[bit_idx] = uart_tx_pin;
                repeat (CLKS_PER_BIT) @(posedge clk);
            end
            if (uart_tx_pin !== 1'b1) begin
                $display("TB_FAIL top_uart_stop_bit");
                $finish;
            end
        end
    endtask

    task expect_display_scan;
        input [2:0] scan_idx;
        input [7:0] exp_anode;
        input [6:0] exp_seg;
        input exp_dp;
        begin
            dut.sevenseg_inst.refresh_counter = {scan_idx, 16'd0};
            #1;
            if (anode !== exp_anode || seg !== exp_seg || seg_dp !== exp_dp) begin
                $display("TB_FAIL top_display scan=%0d anode=%b exp_anode=%b seg=%b exp_seg=%b dp=%b exp_dp=%b",
                         scan_idx, anode, exp_anode, seg, exp_seg, seg_dp, exp_dp);
                $finish;
            end
        end
    endtask

    function [7:0] hex_ascii;
        input [3:0] nibble;
        begin
            hex_ascii = (nibble < 4'd10) ? (8'h30 + {4'd0, nibble}) : (8'h41 + {4'd0, nibble - 4'd10});
        end
    endfunction

    task put_hex_word;
        input integer base;
        input [31:0] value;
        integer j;
        begin
            for (j = 0; j < 8; j = j + 1) begin
                expected[base + j] = hex_ascii(value[(7 - j) * 4 +: 4]);
            end
        end
    endtask

    task fill_expected;
        begin
            expected[0] = "7";
            expected[1] = ",";
            expected[2] = "0";
            expected[3] = "x";
            put_hex_word(4, dut.core_cycle_count);
            expected[12] = ",";
            expected[13] = "C";
            expected[14] = "1";
            expected[15] = "=";
            expected[16] = "0";
            expected[17] = "x";
            put_hex_word(18, dut.core_conv1_cycle_count);
            expected[26] = ",";
            expected[27] = "C";
            expected[28] = "2";
            expected[29] = "=";
            expected[30] = "0";
            expected[31] = "x";
            put_hex_word(32, dut.core_conv2_cycle_count);
            expected[40] = ",";
            expected[41] = "F";
            expected[42] = "C";
            expected[43] = "=";
            expected[44] = "0";
            expected[45] = "x";
            put_hex_word(46, dut.core_fc_cycle_count);
            expected[54] = 8'h0D;
            expected[55] = 8'h0A;
        end
    endtask

    initial begin
        $readmemh("mem/image.mem", image_mem);

        repeat (10) @(posedge clk);
        rst = 1'b0;
        repeat (10) @(posedge clk);

        checksum = 8'd0;
        for (i = 0; i < IMG_SIZE; i = i + 1) begin
            checksum = checksum + image_mem[i];
        end

        send_uart_byte(8'h55);
        send_uart_byte(8'hAA);
        for (i = 0; i < IMG_SIZE; i = i + 1) begin
            send_uart_byte(image_mem[i]);
        end
        send_uart_byte(checksum);

        for (i = 0; i < RESP_LEN; i = i + 1) begin
            recv_uart_byte(observed[i]);
        end

        fill_expected();
        for (i = 0; i < RESP_LEN; i = i + 1) begin
            if (observed[i] !== expected[i]) begin
                $display("TB_FAIL top_uart_response idx=%0d got=0x%02x expected=0x%02x", i, observed[i], expected[i]);
                $finish;
            end
        end

        if (led[0] !== 1'b1 || led[1] !== 1'b0 || led[2] !== 1'b1 || led[3] !== 1'b0 || led[7:4] !== 4'd7) begin
            $display("TB_FAIL top_led led=%b", led);
            $finish;
        end

        expect_display_scan(3'd7, 8'b01111111, 7'b1111000, 1'b1);
        expect_display_scan(3'd6, 8'b10111111, 7'b1111111, 1'b0);

        $display("TOP_UART_E2E_PASS response=7,0x%08h,C1=0x%08h,C2=0x%08h,FC=0x%08h led=%b display=7.010795",
                 dut.core_cycle_count, dut.core_conv1_cycle_count,
                 dut.core_conv2_cycle_count, dut.core_fc_cycle_count, led);
        $finish;
    end
endmodule
