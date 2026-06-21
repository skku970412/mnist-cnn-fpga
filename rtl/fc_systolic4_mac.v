`timescale 1ns/1ps

module fc_systolic4_mac(
    input                    clk,
    input                    rst,
    input                    clear,
    input                    valid,
    input      [7:0]         activation,
    input signed [7:0]       weight0,
    input signed [7:0]       weight1,
    input signed [7:0]       weight2,
    input signed [7:0]       weight3,
    input signed [31:0]      bias0,
    input signed [31:0]      bias1,
    input signed [31:0]      bias2,
    input signed [31:0]      bias3,
    output reg signed [31:0] acc0,
    output reg signed [31:0] acc1,
    output reg signed [31:0] acc2,
    output reg signed [31:0] acc3
);

    wire signed [17:0] act_ext = $signed({10'd0, activation});
    wire signed [17:0] w0_ext = $signed({{10{weight0[7]}}, weight0});
    wire signed [17:0] w1_ext = $signed({{10{weight1[7]}}, weight1});
    wire signed [17:0] w2_ext = $signed({{10{weight2[7]}}, weight2});
    wire signed [17:0] w3_ext = $signed({{10{weight3[7]}}, weight3});

    (* use_dsp = "yes" *) wire signed [35:0] product0 = act_ext * w0_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product1 = act_ext * w1_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product2 = act_ext * w2_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product3 = act_ext * w3_ext;

    always @(posedge clk) begin
        if (rst) begin
            acc0 <= 32'sd0;
            acc1 <= 32'sd0;
            acc2 <= 32'sd0;
            acc3 <= 32'sd0;
        end else if (clear) begin
            acc0 <= bias0;
            acc1 <= bias1;
            acc2 <= bias2;
            acc3 <= bias3;
        end else if (valid) begin
            acc0 <= acc0 + product0[31:0];
            acc1 <= acc1 + product1[31:0];
            acc2 <= acc2 + product2[31:0];
            acc3 <= acc3 + product3[31:0];
        end
    end
endmodule
