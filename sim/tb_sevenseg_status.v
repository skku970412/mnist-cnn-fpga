`timescale 1ns/1ps

module tb_sevenseg_status;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg result_valid = 1'b0;
    reg [3:0] digit = 4'd7;
    reg [31:0] cycle_count = 32'h00010795;
    reg busy = 1'b0;
    reg image_loaded = 1'b0;
    reg checksum_error = 1'b0;
    wire [6:0] seg;
    wire dp;
    wire [7:0] anode;

    always #5 clk = ~clk;

    sevenseg_status dut (
        .clk(clk),
        .rst(rst),
        .result_valid(result_valid),
        .digit(digit),
        .cycle_count(cycle_count),
        .busy(busy),
        .image_loaded(image_loaded),
        .checksum_error(checksum_error),
        .seg(seg),
        .dp(dp),
        .anode(anode)
    );

    function [7:0] expected_anode;
        input [2:0] idx;
        begin
            expected_anode = ~(8'b00000001 << idx);
        end
    endfunction

    task set_scan;
        input [2:0] idx;
        begin
            dut.refresh_counter = {idx, 16'd0};
            #1;
        end
    endtask

    task check_digit;
        input [2:0] idx;
        input [6:0] exp_seg;
        input exp_dp;
        begin
            set_scan(idx);
            if (anode !== expected_anode(idx) || seg !== exp_seg || dp !== exp_dp) begin
                $display("TB_FAIL idx=%0d anode=%b exp_anode=%b seg=%b exp_seg=%b dp=%b exp_dp=%b",
                         idx, anode, expected_anode(idx), seg, exp_seg, dp, exp_dp);
                $finish;
            end
        end
    endtask

    task check_blank;
        input [2:0] idx;
        begin
            set_scan(idx);
            if (anode !== 8'b11111111 || seg !== 7'b1111111 || dp !== 1'b1) begin
                $display("TB_FAIL blank idx=%0d anode=%b seg=%b dp=%b", idx, anode, seg, dp);
                $finish;
            end
        end
    endtask

    initial begin
        repeat (3) @(posedge clk);
        rst = 1'b0;
        @(posedge clk);

        check_blank(3'd0);

        image_loaded = 1'b1;
        check_blank(3'd2);
        check_digit(3'd1, 7'b1000111, 1'b1);
        check_digit(3'd0, 7'b0100001, 1'b1);
        image_loaded = 1'b0;

        busy = 1'b1;
        check_digit(3'd2, 7'b0101111, 1'b1);
        check_digit(3'd1, 7'b1000001, 1'b1);
        check_digit(3'd0, 7'b0101011, 1'b1);
        busy = 1'b0;

        @(negedge clk);
        result_valid = 1'b1;
        @(negedge clk);
        result_valid = 1'b0;
        #1;

        check_digit(3'd7, 7'b1111000, 1'b1);
        check_digit(3'd6, 7'b1111111, 1'b0);
        check_digit(3'd5, 7'b1000000, 1'b1);
        check_digit(3'd4, 7'b1111001, 1'b1);
        check_digit(3'd3, 7'b1000000, 1'b1);
        check_digit(3'd2, 7'b1111000, 1'b1);
        check_digit(3'd1, 7'b0010000, 1'b1);
        check_digit(3'd0, 7'b0010010, 1'b1);

        checksum_error = 1'b1;
        check_digit(3'd2, 7'b0000110, 1'b1);
        check_digit(3'd1, 7'b0101111, 1'b1);
        check_digit(3'd0, 7'b0101111, 1'b1);
        checksum_error = 1'b0;

        $display("SEVENSEG_STATUS_PASS result=7.010795 status=run/Err");
        $finish;
    end
endmodule
