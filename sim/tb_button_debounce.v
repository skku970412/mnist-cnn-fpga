`timescale 1ns/1ps

module tb_button_debounce;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg noisy = 1'b0;
    wire level;
    wire pressed_pulse;

    integer pulse_count;

    always #5 clk = ~clk;

    button_debounce #(
        .STABLE_CYCLES(4)
    ) dut (
        .clk(clk),
        .rst(rst),
        .noisy(noisy),
        .level(level),
        .pressed_pulse(pressed_pulse)
    );

    always @(posedge clk) begin
        if (rst) begin
            pulse_count <= 0;
        end else if (pressed_pulse) begin
            pulse_count <= pulse_count + 1;
        end
    end

    initial begin
        repeat (4) @(posedge clk);
        rst = 1'b0;
        repeat (4) @(posedge clk);

        noisy = 1'b1;
        repeat (2) @(posedge clk);
        noisy = 1'b0;
        repeat (2) @(posedge clk);
        noisy = 1'b1;
        repeat (1) @(posedge clk);
        noisy = 1'b0;
        repeat (8) @(posedge clk);

        if (pulse_count != 0 || level !== 1'b0) begin
            $display("TB_FAIL debounce_bounce pulse_count=%0d level=%b", pulse_count, level);
            $finish;
        end

        noisy = 1'b1;
        repeat (12) @(posedge clk);
        if (pulse_count != 1 || level !== 1'b1) begin
            $display("TB_FAIL debounce_press pulse_count=%0d level=%b", pulse_count, level);
            $finish;
        end

        repeat (12) @(posedge clk);
        if (pulse_count != 1 || level !== 1'b1) begin
            $display("TB_FAIL debounce_hold pulse_count=%0d level=%b", pulse_count, level);
            $finish;
        end

        noisy = 1'b0;
        repeat (12) @(posedge clk);
        if (pulse_count != 1 || level !== 1'b0) begin
            $display("TB_FAIL debounce_release pulse_count=%0d level=%b", pulse_count, level);
            $finish;
        end

        noisy = 1'b1;
        repeat (12) @(posedge clk);
        if (pulse_count != 2 || level !== 1'b1) begin
            $display("TB_FAIL debounce_second_press pulse_count=%0d level=%b", pulse_count, level);
            $finish;
        end

        $display("BUTTON_DEBOUNCE_PASS pulses=%0d", pulse_count);
        $finish;
    end
endmodule
