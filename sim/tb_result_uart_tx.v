`timescale 1ns/1ps

module tb_result_uart_tx;
    localparam RESP_LEN = 56;

    reg clk = 1'b0;
    reg rst = 1'b1;
    reg result_valid = 1'b0;
    reg [3:0] digit = 4'd7;
    reg [31:0] cycle_count = 32'h00010795;
    reg [31:0] conv1_cycle_count = 32'h00001234;
    reg [31:0] conv2_cycle_count = 32'h0000ABCD;
    reg [31:0] fc_cycle_count = 32'h000000EF;
    reg uart_busy = 1'b0;

    wire uart_start;
    wire [7:0] uart_data;

    integer idx;
    reg [7:0] observed [0:RESP_LEN-1];
    reg [7:0] expected [0:RESP_LEN-1];
    reg [2:0] busy_count;
    integer timeout;
    integer i;

    result_uart_tx dut (
        .clk(clk),
        .rst(rst),
        .result_valid(result_valid),
        .digit(digit),
        .cycle_count(cycle_count),
        .conv1_cycle_count(conv1_cycle_count),
        .conv2_cycle_count(conv2_cycle_count),
        .fc_cycle_count(fc_cycle_count),
        .uart_busy(uart_busy),
        .uart_start(uart_start),
        .uart_data(uart_data)
    );

    always #5 clk = ~clk;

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
            put_hex_word(4, cycle_count);
            expected[12] = ",";
            expected[13] = "C";
            expected[14] = "1";
            expected[15] = "=";
            expected[16] = "0";
            expected[17] = "x";
            put_hex_word(18, conv1_cycle_count);
            expected[26] = ",";
            expected[27] = "C";
            expected[28] = "2";
            expected[29] = "=";
            expected[30] = "0";
            expected[31] = "x";
            put_hex_word(32, conv2_cycle_count);
            expected[40] = ",";
            expected[41] = "F";
            expected[42] = "C";
            expected[43] = "=";
            expected[44] = "0";
            expected[45] = "x";
            put_hex_word(46, fc_cycle_count);
            expected[54] = 8'h0D;
            expected[55] = 8'h0A;
        end
    endtask

    initial begin
        fill_expected();

        repeat (5) @(posedge clk);
        rst = 1'b0;
        repeat (2) @(posedge clk);

        idx = 0;
        timeout = 0;
        @(negedge clk);
        result_valid = 1'b1;
        while (idx < RESP_LEN && timeout < 2000) begin
            @(posedge clk);
            #1;
            timeout = timeout + 1;
            if (timeout == 2) begin
                result_valid = 1'b0;
            end
            if (uart_start) begin
                observed[idx] = uart_data;
                idx = idx + 1;
            end
        end

        if (idx != RESP_LEN) begin
            $display("RESULT_UART_TX_FAIL byte_count=%0d", idx);
            for (i = 0; i < idx; i = i + 1) begin
                $display("RESULT_UART_TX_OBS idx=%0d value=0x%02h", i, observed[i]);
            end
            $finish;
        end

        for (i = 0; i < RESP_LEN; i = i + 1) begin
            if (observed[i] !== expected[i]) begin
                $display("RESULT_UART_TX_FAIL idx=%0d expected=0x%02h observed=0x%02h", i, expected[i], observed[i]);
                $finish;
            end
        end

        $display("RESULT_UART_TX_PASS text=7,0x00010795,C1=0x00001234,C2=0x0000ABCD,FC=0x000000EF");
        $finish;
    end

    always @(posedge clk) begin
        if (rst) begin
            uart_busy <= 1'b0;
            busy_count <= 3'd0;
        end else if (uart_start) begin
            uart_busy <= 1'b1;
            busy_count <= 3'd3;
        end else if (busy_count != 3'd0) begin
            busy_count <= busy_count - 3'd1;
            uart_busy <= 1'b1;
        end else begin
            uart_busy <= 1'b0;
        end
    end
endmodule
