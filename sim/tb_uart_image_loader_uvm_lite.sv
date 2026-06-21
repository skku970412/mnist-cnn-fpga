`timescale 1ns/1ps

interface loader_if(input logic clk);
    logic rst;
    logic rx_valid;
    logic [7:0] rx_data;
    logic load_we;
    logic [9:0] load_addr;
    logic [7:0] load_data;
    logic image_loaded;
    logic checksum_error;
endinterface

class packet_item;
    bit good_checksum;
    int unsigned id;

    function new(int unsigned item_id = 0, bit good = 1'b1);
        id = item_id;
        good_checksum = good;
    endfunction

    function byte payload_at(int unsigned index);
        payload_at = byte'(index[7:0]);
    endfunction

    function byte checksum();
        int unsigned sum;
        sum = 0;
        for (int i = 0; i < 784; i++) begin
            sum = (sum + int'(payload_at(i))) & 8'hff;
        end
        checksum = byte'(sum[7:0]);
    endfunction
endclass

class loader_scoreboard;
    virtual loader_if vif;
    int packet_writes;
    int data_errors;
    int loaded_pulses;
    int checksum_errors;
    int good_packets;
    int bad_packets;

    function new(virtual loader_if vif_i);
        vif = vif_i;
        packet_writes = 0;
        data_errors = 0;
        loaded_pulses = 0;
        checksum_errors = 0;
        good_packets = 0;
        bad_packets = 0;
    endfunction

    function void start_packet();
        packet_writes = 0;
        data_errors = 0;
        loaded_pulses = 0;
        checksum_errors = 0;
    endfunction

    function void observe();
        if (vif.load_we) begin
            if (vif.load_addr !== packet_writes[9:0]) begin
                $display("UVM_LITE_ADDR_MISMATCH got=%0d expected=%0d", vif.load_addr, packet_writes);
                data_errors++;
            end
            if (vif.load_data !== packet_writes[7:0]) begin
                $display("UVM_LITE_DATA_MISMATCH got=%0d expected=%0d", vif.load_data, packet_writes[7:0]);
                data_errors++;
            end
            packet_writes++;
        end
        if (vif.image_loaded && packet_writes > 0) begin
            loaded_pulses++;
        end
        if (vif.checksum_error && packet_writes > 0) begin
            checksum_errors++;
        end
    endfunction

    task check_packet(packet_item item);
        if (packet_writes != 784) begin
            $fatal(1, "UVM_LITE_WRITE_COUNT_FAIL id=%0d writes=%0d", item.id, packet_writes);
        end
        if (data_errors != 0) begin
            $fatal(1, "UVM_LITE_DATA_FAIL id=%0d errors=%0d", item.id, data_errors);
        end
        if (item.good_checksum) begin
            if (loaded_pulses != 1 || checksum_errors != 0) begin
                $fatal(1, "UVM_LITE_GOOD_PACKET_FAIL id=%0d loaded=%0d checksum_errors=%0d",
                       item.id, loaded_pulses, checksum_errors);
            end
            good_packets++;
        end else begin
            if (loaded_pulses != 0 || checksum_errors < 1) begin
                $fatal(1, "UVM_LITE_BAD_PACKET_FAIL id=%0d loaded=%0d checksum_errors=%0d",
                       item.id, loaded_pulses, checksum_errors);
            end
            bad_packets++;
        end
    endtask
endclass

class loader_driver;
    virtual loader_if vif;
    loader_scoreboard sb;

    function new(virtual loader_if vif_i, loader_scoreboard sb_i);
        vif = vif_i;
        sb = sb_i;
    endfunction

    task send_byte(byte value);
        vif.rx_data <= value;
        vif.rx_valid <= 1'b1;
        @(posedge vif.clk);
        vif.rx_valid <= 1'b0;
        @(posedge vif.clk);
    endtask

    task send_packet(packet_item item);
        byte csum;
        sb.start_packet();
        send_byte(8'h55);
        send_byte(8'hAA);
        for (int i = 0; i < 784; i++) begin
            send_byte(item.payload_at(i));
        end
        csum = item.checksum();
        if (!item.good_checksum) begin
            csum = csum + 8'd1;
        end
        send_byte(csum);
        repeat (4) @(posedge vif.clk);
        sb.check_packet(item);
    endtask
endclass

module tb_uart_image_loader_uvm_lite;
    logic clk = 1'b0;
    loader_if lif(clk);
    loader_scoreboard sb;
    loader_driver drv;

    always #5 clk = ~clk;

    uart_image_loader dut (
        .clk(clk),
        .rst(lif.rst),
        .rx_valid(lif.rx_valid),
        .rx_data(lif.rx_data),
        .load_we(lif.load_we),
        .load_addr(lif.load_addr),
        .load_data(lif.load_data),
        .image_loaded(lif.image_loaded),
        .checksum_error(lif.checksum_error)
    );

    always @(negedge clk) begin
        if (sb != null && !lif.rst) begin
            sb.observe();
        end
    end

    task reset_dut();
        lif.rst <= 1'b1;
        lif.rx_valid <= 1'b0;
        lif.rx_data <= 8'd0;
        repeat (5) @(posedge clk);
        lif.rst <= 1'b0;
        repeat (2) @(posedge clk);
    endtask

    initial begin
        packet_item item;

        sb = new(lif);
        drv = new(lif, sb);
        reset_dut();

        for (int i = 0; i < 6; i++) begin
            item = new(i, (i != 3));
            drv.send_packet(item);
        end

        $display("UVM_LITE_PASS good_packets=%0d bad_packets=%0d", sb.good_packets, sb.bad_packets);
        $finish;
    end
endmodule
