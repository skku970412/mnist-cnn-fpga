`timescale 1ns/1ps

module button_debounce #(
    parameter integer STABLE_CYCLES = 1000000
)(
    input  clk,
    input  rst,
    input  noisy,
    output reg level,
    output reg pressed_pulse
);

    localparam integer COUNTER_MAX = (STABLE_CYCLES < 1) ? 1 : STABLE_CYCLES;
    localparam integer COUNTER_WIDTH = (COUNTER_MAX <= 1) ? 1 : $clog2(COUNTER_MAX + 1);
    localparam [COUNTER_WIDTH-1:0] COUNT_TARGET = COUNTER_MAX[COUNTER_WIDTH-1:0];

    reg [1:0] sync;
    reg sampled;
    reg [COUNTER_WIDTH-1:0] stable_count;

    always @(posedge clk) begin
        if (rst) begin
            sync <= 2'b00;
            sampled <= 1'b0;
            level <= 1'b0;
            pressed_pulse <= 1'b0;
            stable_count <= {COUNTER_WIDTH{1'b0}};
        end else begin
            sync <= {sync[0], noisy};
            pressed_pulse <= 1'b0;

            if (sync[1] != sampled) begin
                sampled <= sync[1];
                stable_count <= {{(COUNTER_WIDTH-1){1'b0}}, 1'b1};
            end else if (stable_count < COUNT_TARGET) begin
                stable_count <= stable_count + {{(COUNTER_WIDTH-1){1'b0}}, 1'b1};
            end

            if ((stable_count == COUNT_TARGET) && (level != sampled)) begin
                level <= sampled;
                if (sampled) begin
                    pressed_pulse <= 1'b1;
                end
            end
        end
    end

endmodule
