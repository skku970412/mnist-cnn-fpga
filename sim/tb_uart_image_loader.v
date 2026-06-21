`timescale 1ns/1ps

module tb_uart_image_loader;
    reg clk = 1'b0;
    reg rst = 1'b1;
    reg rx_valid = 1'b0;
    reg [7:0] rx_data = 8'd0;

    wire load_we;
    wire [9:0] load_addr;
    wire [7:0] load_data;
    wire image_loaded;
    wire checksum_error;

    integer i;
    integer checksum;
    integer observed_writes;
    integer write_errors;
    integer seen_loaded;
    integer seen_checksum_error;
    integer expected_data;
    integer total_loaded;

    uart_image_loader dut (
        .clk(clk),
        .rst(rst),
        .rx_valid(rx_valid),
        .rx_data(rx_data),
        .load_we(load_we),
        .load_addr(load_addr),
        .load_data(load_data),
        .image_loaded(image_loaded),
        .checksum_error(checksum_error)
    );

    always #5 clk = ~clk;

    always @(negedge clk) begin
        if (!rst) begin
            if (load_we) begin
                expected_data = observed_writes[7:0];
                if (load_addr !== observed_writes[9:0]) begin
                    $display("UART_LOADER_ADDR_FAIL addr=%0d expected=%0d", load_addr, observed_writes);
                    write_errors = write_errors + 1;
                end
                if (load_data !== expected_data[7:0]) begin
                    $display("UART_LOADER_DATA_FAIL data=%0d expected=%0d", load_data, expected_data[7:0]);
                    write_errors = write_errors + 1;
                end
                observed_writes = observed_writes + 1;
            end

            if (image_loaded) begin
                seen_loaded = 1;
                total_loaded = total_loaded + 1;
            end
            if (checksum_error) begin
                seen_checksum_error = 1;
            end
        end
    end

    task reset_dut;
        begin
            rst = 1'b1;
            rx_valid = 1'b0;
            rx_data = 8'd0;
            observed_writes = 0;
            write_errors = 0;
            seen_loaded = 0;
            seen_checksum_error = 0;
            total_loaded = 0;
            repeat (5) @(posedge clk);
            rst = 1'b0;
            repeat (2) @(posedge clk);
        end
    endtask

    task send_byte;
        input [7:0] value;
        begin
            rx_data = value;
            rx_valid = 1'b1;
            @(posedge clk);
            rx_valid = 1'b0;
            @(posedge clk);
        end
    endtask

    task send_payload;
        input integer bad_checksum;
        begin
            checksum = 0;
            send_byte(8'h55);
            send_byte(8'hAA);
            for (i = 0; i < 784; i = i + 1) begin
                checksum = (checksum + (i & 8'hff)) & 8'hff;
                send_byte(i[7:0]);
            end
            if (bad_checksum) begin
                send_byte((checksum + 1) & 8'hff);
            end else begin
                send_byte(checksum[7:0]);
            end
            repeat (4) @(posedge clk);
        end
    endtask

    initial begin
        reset_dut();
        send_byte(8'h00);
        send_payload(0);
        if (observed_writes != 784 || write_errors != 0 || !seen_loaded || seen_checksum_error) begin
            $display("UART_LOADER_GOOD_FAIL writes=%0d errors=%0d loaded=%0d checksum_error=%0d",
                     observed_writes, write_errors, seen_loaded, seen_checksum_error);
            $finish;
        end

        observed_writes = 0;
        write_errors = 0;
        seen_loaded = 0;
        send_payload(0);
        if (observed_writes != 784 || write_errors != 0 || !seen_loaded || seen_checksum_error || total_loaded != 2) begin
            $display("UART_LOADER_BACK_TO_BACK_FAIL writes=%0d errors=%0d loaded=%0d total_loaded=%0d checksum_error=%0d",
                     observed_writes, write_errors, seen_loaded, total_loaded, seen_checksum_error);
            $finish;
        end

        reset_dut();
        send_payload(1);
        if (observed_writes != 784 || write_errors != 0 || seen_loaded || !seen_checksum_error) begin
            $display("UART_LOADER_BAD_FAIL writes=%0d errors=%0d loaded=%0d checksum_error=%0d",
                     observed_writes, write_errors, seen_loaded, seen_checksum_error);
            $finish;
        end

        $display("UART_LOADER_PASS good_writes=784 back_to_back=1 bad_writes=784");
        $finish;
    end
endmodule
