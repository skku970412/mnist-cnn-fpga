`timescale 1ns/1ps

module conv2_channel8_mac(
    input                    clk,
    input                    rst,
    input                    valid,
    input      [7:0]         act0,
    input      [7:0]         act1,
    input      [7:0]         act2,
    input      [7:0]         act3,
    input      [7:0]         act4,
    input      [7:0]         act5,
    input      [7:0]         act6,
    input      [7:0]         act7,
    input signed [7:0]       weight0,
    input signed [7:0]       weight1,
    input signed [7:0]       weight2,
    input signed [7:0]       weight3,
    input signed [7:0]       weight4,
    input signed [7:0]       weight5,
    input signed [7:0]       weight6,
    input signed [7:0]       weight7,
    output reg signed [31:0] partial_sum,
    output reg               valid_out
);

    wire signed [17:0] act0_ext = $signed({10'd0, act0});
    wire signed [17:0] act1_ext = $signed({10'd0, act1});
    wire signed [17:0] act2_ext = $signed({10'd0, act2});
    wire signed [17:0] act3_ext = $signed({10'd0, act3});
    wire signed [17:0] act4_ext = $signed({10'd0, act4});
    wire signed [17:0] act5_ext = $signed({10'd0, act5});
    wire signed [17:0] act6_ext = $signed({10'd0, act6});
    wire signed [17:0] act7_ext = $signed({10'd0, act7});

    wire signed [17:0] weight0_ext = $signed({{10{weight0[7]}}, weight0});
    wire signed [17:0] weight1_ext = $signed({{10{weight1[7]}}, weight1});
    wire signed [17:0] weight2_ext = $signed({{10{weight2[7]}}, weight2});
    wire signed [17:0] weight3_ext = $signed({{10{weight3[7]}}, weight3});
    wire signed [17:0] weight4_ext = $signed({{10{weight4[7]}}, weight4});
    wire signed [17:0] weight5_ext = $signed({{10{weight5[7]}}, weight5});
    wire signed [17:0] weight6_ext = $signed({{10{weight6[7]}}, weight6});
    wire signed [17:0] weight7_ext = $signed({{10{weight7[7]}}, weight7});

    (* use_dsp = "yes" *) wire signed [35:0] product0 = act0_ext * weight0_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product1 = act1_ext * weight1_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product2 = act2_ext * weight2_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product3 = act3_ext * weight3_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product4 = act4_ext * weight4_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product5 = act5_ext * weight5_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product6 = act6_ext * weight6_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product7 = act7_ext * weight7_ext;

    reg signed [31:0] product0_reg;
    reg signed [31:0] product1_reg;
    reg signed [31:0] product2_reg;
    reg signed [31:0] product3_reg;
    reg signed [31:0] product4_reg;
    reg signed [31:0] product5_reg;
    reg signed [31:0] product6_reg;
    reg signed [31:0] product7_reg;
    reg signed [32:0] pair01_sum;
    reg signed [32:0] pair23_sum;
    reg signed [32:0] pair45_sum;
    reg signed [32:0] pair67_sum;
    reg valid_stage0;
    reg valid_stage1;

    wire signed [33:0] quad0_sum = $signed(pair01_sum) + $signed(pair23_sum);
    wire signed [33:0] quad1_sum = $signed(pair45_sum) + $signed(pair67_sum);
    wire signed [34:0] total_sum = $signed(quad0_sum) + $signed(quad1_sum);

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
            pair01_sum <= 33'sd0;
            pair23_sum <= 33'sd0;
            pair45_sum <= 33'sd0;
            pair67_sum <= 33'sd0;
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
            end

            if (valid_stage0) begin
                pair01_sum <= $signed(product0_reg) + $signed(product1_reg);
                pair23_sum <= $signed(product2_reg) + $signed(product3_reg);
                pair45_sum <= $signed(product4_reg) + $signed(product5_reg);
                pair67_sum <= $signed(product6_reg) + $signed(product7_reg);
            end

            if (valid_stage1) begin
                partial_sum <= total_sum[31:0];
            end else begin
                partial_sum <= 32'sd0;
            end
        end
    end
endmodule
