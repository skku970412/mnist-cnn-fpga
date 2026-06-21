`timescale 1ns/1ps

module tb_mnist_cnn_core;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg start = 1'b0;
    reg load_we = 1'b0;
    reg [9:0] load_addr = 10'd0;
    reg [7:0] load_data = 8'd0;

    wire busy;
    wire done;
    wire [3:0] predicted_digit;
    wire [31:0] cycle_count_hw;
    wire [31:0] conv1_cycle_count_hw;
    wire [31:0] conv2_cycle_count_hw;
    wire [31:0] fc_cycle_count_hw;

    reg [7:0] expected_mem [0:0];
    integer cycle_count;

    mnist_cnn_core dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .load_we(load_we),
        .load_addr(load_addr),
        .load_data(load_data),
        .busy(busy),
        .done(done),
        .predicted_digit(predicted_digit),
        .cycle_count(cycle_count_hw),
        .conv1_cycle_count(conv1_cycle_count_hw),
        .conv2_cycle_count(conv2_cycle_count_hw),
        .fc_cycle_count(fc_cycle_count_hw)
    );

    always #5 clk = ~clk;

    initial begin
        $readmemh("mem/expected_digit.mem", expected_mem);
        repeat (5) @(posedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);

        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        cycle_count = 0;
        while (!done && cycle_count < 2000000) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end

        if (!done) begin
            $display("TB_FAIL timeout");
            $finish;
        end

        $display("fc_accs=%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                 dut.fc_acc0, dut.fc_acc1, dut.fc_acc2, dut.fc_acc3, dut.fc_acc4,
                 dut.fc_acc5, dut.fc_acc6, dut.fc_acc7, dut.fc_acc8, dut.fc_acc9);
        $display("predicted_digit=%0d expected=%0d cycles=%0d hw_cycles=%0d", predicted_digit, expected_mem[0][3:0], cycle_count, cycle_count_hw);
        $display("layer_cycles conv1=%0d conv2=%0d fc=%0d sum=%0d",
                 conv1_cycle_count_hw, conv2_cycle_count_hw, fc_cycle_count_hw,
                 conv1_cycle_count_hw + conv2_cycle_count_hw + fc_cycle_count_hw);
        if (cycle_count_hw !== cycle_count) begin
            $display("TB_FAIL cycle_count_mismatch hw=%0d tb=%0d", cycle_count_hw, cycle_count);
            $finish;
        end
        if ((conv1_cycle_count_hw + conv2_cycle_count_hw + fc_cycle_count_hw) !== cycle_count_hw) begin
            $display("TB_FAIL layer_cycle_sum_mismatch total=%0d c1=%0d c2=%0d fc=%0d",
                     cycle_count_hw, conv1_cycle_count_hw, conv2_cycle_count_hw, fc_cycle_count_hw);
            $finish;
        end
        if (predicted_digit === expected_mem[0][3:0]) begin
            $display("TB_PASS");
        end else begin
            $display("TB_FAIL");
        end
        $finish;
    end

endmodule
