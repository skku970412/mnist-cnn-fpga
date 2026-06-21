`timescale 1ns/1ps

module fc_systolic10_mac(
    input                    clk,
    input                    rst,
    input                    clear,
    input                    valid,
    input      [7:0]         activation,
    input signed [7:0]       weight0,
    input signed [7:0]       weight1,
    input signed [7:0]       weight2,
    input signed [7:0]       weight3,
    input signed [7:0]       weight4,
    input signed [7:0]       weight5,
    input signed [7:0]       weight6,
    input signed [7:0]       weight7,
    input signed [7:0]       weight8,
    input signed [7:0]       weight9,
    input signed [31:0]      bias0,
    input signed [31:0]      bias1,
    input signed [31:0]      bias2,
    input signed [31:0]      bias3,
    input signed [31:0]      bias4,
    input signed [31:0]      bias5,
    input signed [31:0]      bias6,
    input signed [31:0]      bias7,
    input signed [31:0]      bias8,
    input signed [31:0]      bias9,
    output reg signed [31:0] acc0,
    output reg signed [31:0] acc1,
    output reg signed [31:0] acc2,
    output reg signed [31:0] acc3,
    output reg signed [31:0] acc4,
    output reg signed [31:0] acc5,
    output reg signed [31:0] acc6,
    output reg signed [31:0] acc7,
    output reg signed [31:0] acc8,
    output reg signed [31:0] acc9
);

    wire signed [17:0] act_ext = $signed({10'd0, activation});
    wire signed [17:0] w0_ext = $signed({{10{weight0[7]}}, weight0});
    wire signed [17:0] w1_ext = $signed({{10{weight1[7]}}, weight1});
    wire signed [17:0] w2_ext = $signed({{10{weight2[7]}}, weight2});
    wire signed [17:0] w3_ext = $signed({{10{weight3[7]}}, weight3});
    wire signed [17:0] w4_ext = $signed({{10{weight4[7]}}, weight4});
    wire signed [17:0] w5_ext = $signed({{10{weight5[7]}}, weight5});
    wire signed [17:0] w6_ext = $signed({{10{weight6[7]}}, weight6});
    wire signed [17:0] w7_ext = $signed({{10{weight7[7]}}, weight7});
    wire signed [17:0] w8_ext = $signed({{10{weight8[7]}}, weight8});
    wire signed [17:0] w9_ext = $signed({{10{weight9[7]}}, weight9});

    (* use_dsp = "yes" *) wire signed [35:0] product0 = act_ext * w0_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product1 = act_ext * w1_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product2 = act_ext * w2_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product3 = act_ext * w3_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product4 = act_ext * w4_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product5 = act_ext * w5_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product6 = act_ext * w6_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product7 = act_ext * w7_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product8 = act_ext * w8_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product9 = act_ext * w9_ext;

    always @(posedge clk) begin
        if (rst) begin
            acc0 <= 32'sd0;
            acc1 <= 32'sd0;
            acc2 <= 32'sd0;
            acc3 <= 32'sd0;
            acc4 <= 32'sd0;
            acc5 <= 32'sd0;
            acc6 <= 32'sd0;
            acc7 <= 32'sd0;
            acc8 <= 32'sd0;
            acc9 <= 32'sd0;
        end else if (clear) begin
            acc0 <= bias0;
            acc1 <= bias1;
            acc2 <= bias2;
            acc3 <= bias3;
            acc4 <= bias4;
            acc5 <= bias5;
            acc6 <= bias6;
            acc7 <= bias7;
            acc8 <= bias8;
            acc9 <= bias9;
        end else if (valid) begin
            acc0 <= acc0 + product0[31:0];
            acc1 <= acc1 + product1[31:0];
            acc2 <= acc2 + product2[31:0];
            acc3 <= acc3 + product3[31:0];
            acc4 <= acc4 + product4[31:0];
            acc5 <= acc5 + product5[31:0];
            acc6 <= acc6 + product6[31:0];
            acc7 <= acc7 + product7[31:0];
            acc8 <= acc8 + product8[31:0];
            acc9 <= acc9 + product9[31:0];
        end
    end
endmodule
