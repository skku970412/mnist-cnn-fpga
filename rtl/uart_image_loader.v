`timescale 1ns/1ps

module uart_image_loader(
    input        clk,
    input        rst,
    input        rx_valid,
    input  [7:0] rx_data,
    output reg        load_we,
    output reg [9:0]  load_addr,
    output reg [7:0]  load_data,
    output reg        image_loaded,
    output reg        checksum_error
);

    localparam IMG_SIZE = 784;

    localparam S_SYNC0    = 3'd0;
    localparam S_SYNC1    = 3'd1;
    localparam S_PAYLOAD  = 3'd2;
    localparam S_CHECKSUM = 3'd3;

    reg [2:0] state;
    reg [9:0] count;
    reg [7:0] checksum;

    always @(posedge clk) begin
        if (rst) begin
            state <= S_SYNC0;
            count <= 10'd0;
            checksum <= 8'd0;
            load_we <= 1'b0;
            load_addr <= 10'd0;
            load_data <= 8'd0;
            image_loaded <= 1'b0;
            checksum_error <= 1'b0;
        end else begin
            load_we <= 1'b0;
            image_loaded <= 1'b0;

            if (rx_valid) begin
                case (state)
                    S_SYNC0: begin
                        checksum_error <= 1'b0;
                        if (rx_data == 8'h55) begin
                            state <= S_SYNC1;
                        end
                    end

                    S_SYNC1: begin
                        if (rx_data == 8'hAA) begin
                            count <= 10'd0;
                            checksum <= 8'd0;
                            state <= S_PAYLOAD;
                        end else if (rx_data != 8'h55) begin
                            state <= S_SYNC0;
                        end
                    end

                    S_PAYLOAD: begin
                        load_we <= 1'b1;
                        load_addr <= count;
                        load_data <= rx_data;
                        checksum <= checksum + rx_data;
                        if (count == IMG_SIZE - 1) begin
                            state <= S_CHECKSUM;
                        end else begin
                            count <= count + 10'd1;
                        end
                    end

                    S_CHECKSUM: begin
                        if (rx_data == checksum) begin
                            image_loaded <= 1'b1;
                            checksum_error <= 1'b0;
                            state <= S_SYNC0;
                        end else begin
                            checksum_error <= 1'b1;
                            state <= S_SYNC0;
                        end
                    end

                    default: state <= S_SYNC0;
                endcase
            end
        end
    end

endmodule
