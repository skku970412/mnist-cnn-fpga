`timescale 1ns/1ps

module sevenseg_digit(
    input        clk,
    input        rst,
    input  [3:0] digit,
    input        valid,
    output reg [6:0] seg,
    output reg       dp,
    output reg [7:0] anode
);

    reg [16:0] refresh_counter;

    always @(posedge clk) begin
        if (rst) begin
            refresh_counter <= 17'd0;
        end else begin
            refresh_counter <= refresh_counter + 17'd1;
        end
    end

    always @(*) begin
        anode = valid ? 8'b11111110 : 8'b11111111;
        dp = valid ? refresh_counter[16] : 1'b1;
        case (digit)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0010000;
            default: seg = 7'b1111111;
        endcase
    end

endmodule
