`timescale 1ns/1ps

module result_uart_tx(
    input        clk,
    input        rst,
    input        result_valid,
    input  [3:0] digit,
    input [31:0] cycle_count,
    input [31:0] conv1_cycle_count,
    input [31:0] conv2_cycle_count,
    input [31:0] fc_cycle_count,
    input        uart_busy,
    output reg        uart_start,
    output reg [7:0]  uart_data
);

    localparam [1:0] S_IDLE = 2'd0;
    localparam [1:0] S_SEND = 2'd1;
    localparam [1:0] S_WAIT = 2'd2;
    localparam [5:0] FRAME_LEN = 6'd56;

    reg [1:0] state;
    reg [5:0] byte_index;
    reg [3:0] digit_latched;
    reg [31:0] cycle_latched;
    reg [31:0] conv1_latched;
    reg [31:0] conv2_latched;
    reg [31:0] fc_latched;
    reg result_valid_d;

    wire result_pulse = result_valid & ~result_valid_d;

    function [7:0] hex_ascii;
        input [3:0] nibble;
        begin
            if (nibble < 4'd10) begin
                hex_ascii = 8'h30 + {4'd0, nibble};
            end else begin
                hex_ascii = 8'h41 + {4'd0, nibble - 4'd10};
            end
        end
    endfunction

    function [7:0] hex_from_word;
        input [31:0] word;
        input [2:0] idx;
        begin
            hex_from_word = hex_ascii(word[(3'd7 - idx) * 4 +: 4]);
        end
    endfunction

    function [7:0] frame_byte;
        input [5:0] idx;
        begin
            case (idx)
                6'd0:  frame_byte = {4'h3, digit_latched};
                6'd1:  frame_byte = 8'h2C;
                6'd2:  frame_byte = 8'h30;
                6'd3:  frame_byte = 8'h78;
                6'd4, 6'd5, 6'd6, 6'd7,
                6'd8, 6'd9, 6'd10, 6'd11:
                    frame_byte = hex_from_word(cycle_latched, idx[2:0] - 3'd4);
                6'd12: frame_byte = 8'h2C;
                6'd13: frame_byte = 8'h43;
                6'd14: frame_byte = 8'h31;
                6'd15: frame_byte = 8'h3D;
                6'd16: frame_byte = 8'h30;
                6'd17: frame_byte = 8'h78;
                6'd18, 6'd19, 6'd20, 6'd21,
                6'd22, 6'd23, 6'd24, 6'd25:
                    frame_byte = hex_from_word(conv1_latched, idx[2:0] - 3'd2);
                6'd26: frame_byte = 8'h2C;
                6'd27: frame_byte = 8'h43;
                6'd28: frame_byte = 8'h32;
                6'd29: frame_byte = 8'h3D;
                6'd30: frame_byte = 8'h30;
                6'd31: frame_byte = 8'h78;
                6'd32, 6'd33, 6'd34, 6'd35,
                6'd36, 6'd37, 6'd38, 6'd39:
                    frame_byte = hex_from_word(conv2_latched, idx[2:0]);
                6'd40: frame_byte = 8'h2C;
                6'd41: frame_byte = 8'h46;
                6'd42: frame_byte = 8'h43;
                6'd43: frame_byte = 8'h3D;
                6'd44: frame_byte = 8'h30;
                6'd45: frame_byte = 8'h78;
                6'd46, 6'd47, 6'd48, 6'd49,
                6'd50, 6'd51, 6'd52, 6'd53:
                    frame_byte = hex_from_word(fc_latched, idx[2:0] - 3'd6);
                6'd54: frame_byte = 8'h0D;
                6'd55: frame_byte = 8'h0A;
                default: frame_byte = 8'h0A;
            endcase
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            result_valid_d <= 1'b0;
        end else begin
            result_valid_d <= result_valid;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            state <= S_IDLE;
            byte_index <= 6'd0;
            digit_latched <= 4'd0;
            cycle_latched <= 32'd0;
            conv1_latched <= 32'd0;
            conv2_latched <= 32'd0;
            fc_latched <= 32'd0;
            uart_start <= 1'b0;
            uart_data <= 8'h30;
        end else begin
            uart_start <= 1'b0;
            case (state)
                S_IDLE: begin
                    if (result_pulse) begin
                        digit_latched <= digit;
                        cycle_latched <= cycle_count;
                        conv1_latched <= conv1_cycle_count;
                        conv2_latched <= conv2_cycle_count;
                        fc_latched <= fc_cycle_count;
                        byte_index <= 6'd0;
                        state <= S_SEND;
                    end
                end

                S_SEND: begin
                    if (!uart_busy) begin
                        uart_data <= frame_byte(byte_index);
                        uart_start <= 1'b1;
                        state <= S_WAIT;
                    end
                end

                S_WAIT: begin
                    if (uart_busy) begin
                        if (byte_index == FRAME_LEN - 6'd1) begin
                            state <= S_IDLE;
                        end else begin
                            byte_index <= byte_index + 6'd1;
                            state <= S_SEND;
                        end
                    end
                end

                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

endmodule
