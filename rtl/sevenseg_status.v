`timescale 1ns/1ps

module sevenseg_status(
    input        clk,
    input        rst,
    input        result_valid,
    input  [3:0] digit,
    input  [31:0] cycle_count,
    input        busy,
    input        image_loaded,
    input        checksum_error,
    output reg [6:0] seg,
    output reg       dp,
    output reg [7:0] anode
);

    localparam [4:0] GLYPH_BLANK = 5'h10;
    localparam [4:0] GLYPH_E     = 5'h11;
    localparam [4:0] GLYPH_R     = 5'h12;
    localparam [4:0] GLYPH_U     = 5'h13;
    localparam [4:0] GLYPH_N     = 5'h14;
    localparam [4:0] GLYPH_L     = 5'h15;
    localparam [4:0] GLYPH_D     = 5'h16;

    reg [18:0] refresh_counter;
    reg [3:0]  digit_latched;
    reg [31:0] cycle_latched;
    reg        result_seen;

    wire [2:0] scan_index = refresh_counter[18:16];

    always @(posedge clk) begin
        if (rst) begin
            refresh_counter <= 19'd0;
            digit_latched <= 4'd0;
            cycle_latched <= 32'd0;
            result_seen <= 1'b0;
        end else begin
            refresh_counter <= refresh_counter + 19'd1;
            if (result_valid) begin
                digit_latched <= digit;
                cycle_latched <= cycle_count;
                result_seen <= 1'b1;
            end
        end
    end

    function [6:0] glyph_to_seg;
        input [4:0] glyph;
        begin
            case (glyph)
                5'h00: glyph_to_seg = 7'b1000000;
                5'h01: glyph_to_seg = 7'b1111001;
                5'h02: glyph_to_seg = 7'b0100100;
                5'h03: glyph_to_seg = 7'b0110000;
                5'h04: glyph_to_seg = 7'b0011001;
                5'h05: glyph_to_seg = 7'b0010010;
                5'h06: glyph_to_seg = 7'b0000010;
                5'h07: glyph_to_seg = 7'b1111000;
                5'h08: glyph_to_seg = 7'b0000000;
                5'h09: glyph_to_seg = 7'b0010000;
                5'h0A: glyph_to_seg = 7'b0001000;
                5'h0B: glyph_to_seg = 7'b0000011;
                5'h0C: glyph_to_seg = 7'b1000110;
                5'h0D: glyph_to_seg = 7'b0100001;
                5'h0E: glyph_to_seg = 7'b0000110;
                5'h0F: glyph_to_seg = 7'b0001110;
                GLYPH_E: glyph_to_seg = 7'b0000110;
                GLYPH_R: glyph_to_seg = 7'b0101111;
                GLYPH_U: glyph_to_seg = 7'b1000001;
                GLYPH_N: glyph_to_seg = 7'b0101011;
                GLYPH_L: glyph_to_seg = 7'b1000111;
                GLYPH_D: glyph_to_seg = 7'b0100001;
                default: glyph_to_seg = 7'b1111111;
            endcase
        end
    endfunction

    function [4:0] result_glyph;
        input [2:0] idx;
        begin
            case (idx)
                3'd7: result_glyph = {1'b0, digit_latched};
                3'd6: result_glyph = GLYPH_BLANK;
                3'd5: result_glyph = {1'b0, cycle_latched[23:20]};
                3'd4: result_glyph = {1'b0, cycle_latched[19:16]};
                3'd3: result_glyph = {1'b0, cycle_latched[15:12]};
                3'd2: result_glyph = {1'b0, cycle_latched[11:8]};
                3'd1: result_glyph = {1'b0, cycle_latched[7:4]};
                default: result_glyph = {1'b0, cycle_latched[3:0]};
            endcase
        end
    endfunction

    function [4:0] status_glyph;
        input [2:0] idx;
        begin
            status_glyph = GLYPH_BLANK;
            if (checksum_error) begin
                case (idx)
                    3'd2: status_glyph = GLYPH_E;
                    3'd1: status_glyph = GLYPH_R;
                    3'd0: status_glyph = GLYPH_R;
                    default: status_glyph = GLYPH_BLANK;
                endcase
            end else if (busy) begin
                case (idx)
                    3'd2: status_glyph = GLYPH_R;
                    3'd1: status_glyph = GLYPH_U;
                    3'd0: status_glyph = GLYPH_N;
                    default: status_glyph = GLYPH_BLANK;
                endcase
            end else if (result_seen) begin
                status_glyph = result_glyph(idx);
            end else if (image_loaded) begin
                case (idx)
                    3'd1: status_glyph = GLYPH_L;
                    3'd0: status_glyph = GLYPH_D;
                    default: status_glyph = GLYPH_BLANK;
                endcase
            end
        end
    endfunction

    always @(*) begin
        seg = glyph_to_seg(status_glyph(scan_index));
        dp = !((!checksum_error) && (!busy) && result_seen && (scan_index == 3'd6));
        if (status_glyph(scan_index) == GLYPH_BLANK && dp) begin
            anode = 8'b11111111;
        end else begin
            anode = ~(8'b00000001 << scan_index);
        end
    end

endmodule
