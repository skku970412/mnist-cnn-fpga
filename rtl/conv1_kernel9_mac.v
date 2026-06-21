`timescale 1ns/1ps

module conv1_kernel9_mac(
    input                    clk,
    input                    rst,
    input                    valid,
    input                    valid0,
    input                    valid1,
    input                    valid2,
    input                    valid3,
    input                    valid4,
    input                    valid5,
    input                    valid6,
    input                    valid7,
    input                    valid8,
    input      [7:0]         act0,
    input      [7:0]         act1,
    input      [7:0]         act2,
    input      [7:0]         act3,
    input      [7:0]         act4,
    input      [7:0]         act5,
    input      [7:0]         act6,
    input      [7:0]         act7,
    input      [7:0]         act8,
    input signed [7:0]       weight0,
    input signed [7:0]       weight1,
    input signed [7:0]       weight2,
    input signed [7:0]       weight3,
    input signed [7:0]       weight4,
    input signed [7:0]       weight5,
    input signed [7:0]       weight6,
    input signed [7:0]       weight7,
    input signed [7:0]       weight8,
    output reg signed [31:0] partial_sum,
    output reg               valid_out
);

    wire signed [17:0] act0_ext = valid0 ? $signed({10'd0, act0}) : 18'sd0;
    wire signed [17:0] act1_ext = valid1 ? $signed({10'd0, act1}) : 18'sd0;
    wire signed [17:0] act2_ext = valid2 ? $signed({10'd0, act2}) : 18'sd0;
    wire signed [17:0] act3_ext = valid3 ? $signed({10'd0, act3}) : 18'sd0;
    wire signed [17:0] act4_ext = valid4 ? $signed({10'd0, act4}) : 18'sd0;
    wire signed [17:0] act5_ext = valid5 ? $signed({10'd0, act5}) : 18'sd0;
    wire signed [17:0] act6_ext = valid6 ? $signed({10'd0, act6}) : 18'sd0;
    wire signed [17:0] act7_ext = valid7 ? $signed({10'd0, act7}) : 18'sd0;
    wire signed [17:0] act8_ext = valid8 ? $signed({10'd0, act8}) : 18'sd0;

    wire signed [17:0] weight0_ext = valid0 ? $signed({{10{weight0[7]}}, weight0}) : 18'sd0;
    wire signed [17:0] weight1_ext = valid1 ? $signed({{10{weight1[7]}}, weight1}) : 18'sd0;
    wire signed [17:0] weight2_ext = valid2 ? $signed({{10{weight2[7]}}, weight2}) : 18'sd0;
    wire signed [17:0] weight3_ext = valid3 ? $signed({{10{weight3[7]}}, weight3}) : 18'sd0;
    wire signed [17:0] weight4_ext = valid4 ? $signed({{10{weight4[7]}}, weight4}) : 18'sd0;
    wire signed [17:0] weight5_ext = valid5 ? $signed({{10{weight5[7]}}, weight5}) : 18'sd0;
    wire signed [17:0] weight6_ext = valid6 ? $signed({{10{weight6[7]}}, weight6}) : 18'sd0;
    wire signed [17:0] weight7_ext = valid7 ? $signed({{10{weight7[7]}}, weight7}) : 18'sd0;
    wire signed [17:0] weight8_ext = valid8 ? $signed({{10{weight8[7]}}, weight8}) : 18'sd0;

    (* use_dsp = "yes" *) wire signed [35:0] product0 = act0_ext * weight0_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product1 = act1_ext * weight1_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product2 = act2_ext * weight2_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product3 = act3_ext * weight3_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product4 = act4_ext * weight4_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product5 = act5_ext * weight5_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product6 = act6_ext * weight6_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product7 = act7_ext * weight7_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product8 = act8_ext * weight8_ext;

    reg signed [31:0] product0_reg;
    reg signed [31:0] product1_reg;
    reg signed [31:0] product2_reg;
    reg signed [31:0] product3_reg;
    reg signed [31:0] product4_reg;
    reg signed [31:0] product5_reg;
    reg signed [31:0] product6_reg;
    reg signed [31:0] product7_reg;
    reg signed [31:0] product8_reg;
    (* use_dsp = "no" *) reg signed [33:0] sum012_reg;
    (* use_dsp = "no" *) reg signed [33:0] sum345_reg;
    (* use_dsp = "no" *) reg signed [33:0] sum678_reg;
    reg valid_stage0;
    reg valid_stage1;

    (* use_dsp = "no" *) wire signed [35:0] total_sum =
        $signed(sum012_reg) + $signed(sum345_reg) + $signed(sum678_reg);

    always @(posedge clk) begin
        if (rst) begin
            product0_reg <= 32'sd0;
            product1_reg <= 32'sd0;
            product2_reg <= 32'sd0;
            product3_reg <= 32'sd0;
            product4_reg <= 32'sd0;
            product5_reg <= 32'sd0;
            product6_reg <= 32'sd0;
            product7_reg <= 32'sd0;
            product8_reg <= 32'sd0;
            sum012_reg <= 34'sd0;
            sum345_reg <= 34'sd0;
            sum678_reg <= 34'sd0;
            partial_sum <= 32'sd0;
            valid_stage0 <= 1'b0;
            valid_stage1 <= 1'b0;
            valid_out <= 1'b0;
        end else begin
            valid_stage0 <= valid;
            valid_stage1 <= valid_stage0;
            valid_out <= valid_stage1;

            if (valid) begin
                product0_reg <= product0[31:0];
                product1_reg <= product1[31:0];
                product2_reg <= product2[31:0];
                product3_reg <= product3[31:0];
                product4_reg <= product4[31:0];
                product5_reg <= product5[31:0];
                product6_reg <= product6[31:0];
                product7_reg <= product7[31:0];
                product8_reg <= product8[31:0];
            end

            if (valid_stage0) begin
                sum012_reg <= $signed(product0_reg) + $signed(product1_reg) + $signed(product2_reg);
                sum345_reg <= $signed(product3_reg) + $signed(product4_reg) + $signed(product5_reg);
                sum678_reg <= $signed(product6_reg) + $signed(product7_reg) + $signed(product8_reg);
            end

            if (valid_stage1) begin
                partial_sum <= total_sum[31:0];
            end
        end
    end
endmodule
