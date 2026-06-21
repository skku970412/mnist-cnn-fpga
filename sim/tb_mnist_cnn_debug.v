`timescale 1ns/1ps

module tb_mnist_cnn_debug;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg start = 1'b0;

    wire busy;
    wire done;
    wire [3:0] predicted_digit;
    wire [31:0] cycle_count_hw;
    wire [31:0] conv1_cycle_count_hw;
    wire [31:0] conv2_cycle_count_hw;
    wire [31:0] fc_cycle_count_hw;

    integer cycle_count;
    integer i;
    integer p1_sum;
    integer p2_sum;
    integer p1_sum0;
    integer p1_sum1;
    integer p1_sum2;
    integer p1_sum3;
    integer p1_sum4;
    integer p1_sum5;
    integer p1_sum6;
    integer p1_sum7;
    integer fd;

    mnist_cnn_core dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .load_we(1'b0),
        .load_addr(10'd0),
        .load_data(8'd0),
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

        p1_sum = 0;
        p1_sum0 = 0;
        p1_sum1 = 0;
        p1_sum2 = 0;
        p1_sum3 = 0;
        p1_sum4 = 0;
        p1_sum5 = 0;
        p1_sum6 = 0;
        p1_sum7 = 0;
        for (i = 0; i < 196; i = i + 1) begin
            p1_sum0 = p1_sum0 + dut.p1_mem0[i];
            p1_sum1 = p1_sum1 + dut.p1_mem1[i];
            p1_sum2 = p1_sum2 + dut.p1_mem2[i];
            p1_sum3 = p1_sum3 + dut.p1_mem3[i];
            p1_sum4 = p1_sum4 + dut.p1_mem4[i];
            p1_sum5 = p1_sum5 + dut.p1_mem5[i];
            p1_sum6 = p1_sum6 + dut.p1_mem6[i];
            p1_sum7 = p1_sum7 + dut.p1_mem7[i];
            p1_sum = p1_sum + dut.p1_mem0[i] + dut.p1_mem1[i] + dut.p1_mem2[i] + dut.p1_mem3[i]
                    + dut.p1_mem4[i] + dut.p1_mem5[i] + dut.p1_mem6[i] + dut.p1_mem7[i];
        end

        p2_sum = 0;
        for (i = 0; i < 784; i = i + 1) begin
            p2_sum = p2_sum + dut.p2_mem[i];
        end

        $display("DEBUG predicted=%0d cycles=%0d hw_cycles=%0d conv1_cycles=%0d conv2_cycles=%0d fc_cycles=%0d p1_sum=%0d p2_sum=%0d",
                 predicted_digit, cycle_count, cycle_count_hw, conv1_cycle_count_hw,
                 conv2_cycle_count_hw, fc_cycle_count_hw, p1_sum, p2_sum);
        $display("DEBUG p1_bank_sums=%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                 p1_sum0, p1_sum1, p1_sum2, p1_sum3, p1_sum4, p1_sum5, p1_sum6, p1_sum7);
        $display("DEBUG p1_probe ch1[164]=%0d ch2[80]=%0d ch3[12]=%0d ch4[64]=%0d ch5[76]=%0d ch6[0]=%0d ch7[12]=%0d",
                 dut.p1_mem1[164], dut.p1_mem2[80], dut.p1_mem3[12], dut.p1_mem4[64],
                 dut.p1_mem5[76], dut.p1_mem6[0], dut.p1_mem7[12]);
        fd = $fopen("results/debug_rtl_p1.csv", "w");
        $fwrite(fd, "idx,ch0,ch1,ch2,ch3,ch4,ch5,ch6,ch7\n");
        for (i = 0; i < 196; i = i + 1) begin
            $fwrite(fd, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d\n",
                    i,
                    dut.p1_mem0[i], dut.p1_mem1[i], dut.p1_mem2[i], dut.p1_mem3[i],
                    dut.p1_mem4[i], dut.p1_mem5[i], dut.p1_mem6[i], dut.p1_mem7[i]);
        end
        $fclose(fd);
        $display("DEBUG fc_accs=%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                 dut.fc_acc0, dut.fc_acc1, dut.fc_acc2, dut.fc_acc3, dut.fc_acc4,
                 dut.fc_acc5, dut.fc_acc6, dut.fc_acc7, dut.fc_acc8, dut.fc_acc9);
        $finish;
    end
endmodule
