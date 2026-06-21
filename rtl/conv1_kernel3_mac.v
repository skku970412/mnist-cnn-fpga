`timescale 1ns/1ps

module conv1_kernel3_mac(
    input                    clk,
    input                    rst,
    input                    valid,
    input                    valid0,
    input                    valid1,
    input                    valid2,
    input      [7:0]         act0,
    input      [7:0]         act1,
    input      [7:0]         act2,
    input signed [7:0]       weight0,
    input signed [7:0]       weight1,
    input signed [7:0]       weight2,
    output signed [31:0]     partial_sum,
    output reg               valid_out
);

    wire signed [17:0] act0_ext = valid0 ? $signed({10'd0, act0}) : 18'sd0;
    wire signed [17:0] act1_ext = valid1 ? $signed({10'd0, act1}) : 18'sd0;
    wire signed [17:0] act2_ext = valid2 ? $signed({10'd0, act2}) : 18'sd0;

    wire signed [17:0] weight0_ext = valid0 ? $signed({{10{weight0[7]}}, weight0}) : 18'sd0;
    wire signed [17:0] weight1_ext = valid1 ? $signed({{10{weight1[7]}}, weight1}) : 18'sd0;
    wire signed [17:0] weight2_ext = valid2 ? $signed({{10{weight2[7]}}, weight2}) : 18'sd0;

    (* use_dsp = "yes" *) wire signed [35:0] product0 = act0_ext * weight0_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product1 = act1_ext * weight1_ext;
    (* use_dsp = "yes" *) wire signed [35:0] product2 = act2_ext * weight2_ext;

    reg signed [31:0] product0_reg;
    reg signed [31:0] product1_reg;
    reg signed [31:0] product2_reg;
    reg valid_stage0;

    wire signed [32:0] pair01_sum = $signed(product0_reg) + $signed(product1_reg);
    wire signed [33:0] total_sum = $signed(pair01_sum) + $signed(product2_reg);

    assign partial_sum = valid_stage0 ? total_sum[31:0] : 32'sd0;

    always @(posedge clk) begin
        if (rst) begin
            product0_reg <= 32'sd0;
            product1_reg <= 32'sd0;
            product2_reg <= 32'sd0;
            valid_stage0 <= 1'b0;
            valid_out <= 1'b0;
        end else begin
            valid_stage0 <= valid;
            valid_out <= valid_stage0;

            if (valid) begin
                product0_reg <= product0[31:0];
                product1_reg <= product1[31:0];
                product2_reg <= product2[31:0];
            end

        end
    end
endmodule
