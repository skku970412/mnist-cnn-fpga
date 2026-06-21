`timescale 1ns/1ps

module mnist_cnn_core #(
    parameter IMAGE_MEM_FILE = "mem/image.mem",
    parameter W1_MEM_FILE    = "mem/w1.mem",
    parameter B1_MEM_FILE    = "mem/b1.mem",
    parameter W2_MEM_FILE    = "mem/w2.mem",
    parameter B2_MEM_FILE    = "mem/b2.mem",
    parameter WFC_MEM_FILE   = "mem/wfc.mem",
    parameter BFC_MEM_FILE   = "mem/bfc.mem",
    parameter CONV1_SHIFT    = 7,
    parameter CONV2_SHIFT    = 9
)(
    input              clk,
    input              rst,
    input              start,
    input              load_we,
    input      [9:0]   load_addr,
    input      [7:0]   load_data,
    output reg         busy,
    output reg         done,
    output reg [3:0]   predicted_digit,
    output reg [31:0]  cycle_count,
    output reg [31:0]  conv1_cycle_count,
    output reg [31:0]  conv2_cycle_count,
    output reg [31:0]  fc_cycle_count
);

    localparam IMG_W = 28;
    localparam P1_W  = 14;
    localparam P2_W  = 7;

    localparam IMG_SIZE = 784;
    localparam P1_SIZE  = 1568;
    localparam P1_SPATIAL_SIZE = 196;
    localparam P2_SIZE  = 784;
    localparam W1_SIZE  = 72;
    localparam W2_SIZE  = 1152;
    localparam WFC_SIZE = 7840;

    localparam [4:0] CONV1_SHIFT_VALUE = CONV1_SHIFT;
    localparam [4:0] CONV2_SHIFT_VALUE = CONV2_SHIFT;
    localparam signed [31:0] LOGIT_MIN = 32'sh80000000;

    localparam [5:0] S_IDLE            = 6'd0;
    localparam [5:0] S_P1_INIT         = 6'd1;
    localparam [5:0] S_P1_CONV_INIT    = 6'd2;
    localparam [5:0] S_P1_ADDR         = 6'd3;
    localparam [5:0] S_P1_READ         = 6'd4;
    localparam [5:0] S_P1_MUL          = 6'd5;
    localparam [5:0] S_P1_REDUCE0      = 6'd6;
    localparam [5:0] S_P1_REDUCE1      = 6'd7;
    localparam [5:0] S_P1_ACC          = 6'd8;
    localparam [5:0] S_P1_POOL         = 6'd9;
    localparam [5:0] S_P1_STORE        = 6'd10;
    localparam [5:0] S_P2_INIT         = 6'd11;
    localparam [5:0] S_P2_CONV_INIT    = 6'd12;
    localparam [5:0] S_P2_ADDR         = 6'd13;
    localparam [5:0] S_P2_READ         = 6'd14;
    localparam [5:0] S_P2_MUL          = 6'd15;
    localparam [5:0] S_P2_REDUCE0      = 6'd16;
    localparam [5:0] S_P2_REDUCE1      = 6'd17;
    localparam [5:0] S_P2_ACC          = 6'd18;
    localparam [5:0] S_P2_POOL         = 6'd19;
    localparam [5:0] S_P2_STORE        = 6'd20;
    localparam [5:0] S_P2_STORE1       = 6'd21;
    localparam [5:0] S_P2_STORE2       = 6'd22;
    localparam [5:0] S_P2_STORE3       = 6'd23;
    localparam [5:0] S_P2_STORE4       = 6'd24;
    localparam [5:0] S_P2_STORE5       = 6'd25;
    localparam [5:0] S_P2_STORE6       = 6'd26;
    localparam [5:0] S_P2_STORE7       = 6'd27;
    localparam [5:0] S_P2_STORE8       = 6'd28;
    localparam [5:0] S_P2_STORE9       = 6'd29;
    localparam [5:0] S_P2_STORE10      = 6'd30;
    localparam [5:0] S_P2_STORE11      = 6'd31;
    localparam [5:0] S_P2_STORE12      = 6'd32;
    localparam [5:0] S_P2_STORE13      = 6'd33;
    localparam [5:0] S_P2_STORE14      = 6'd34;
    localparam [5:0] S_P2_STORE15      = 6'd35;
    localparam [5:0] S_FC_INIT         = 6'd36;
    localparam [5:0] S_FC_ADDR         = 6'd37;
    localparam [5:0] S_FC_MUL          = 6'd38;
    localparam [5:0] S_FC_ACC          = 6'd39;
    localparam [5:0] S_FC_PAIR_REDUCE  = 6'd40;
    localparam [5:0] S_FC_GROUP_REDUCE = 6'd41;
    localparam [5:0] S_FC_CLASS_DONE   = 6'd42;
    localparam [5:0] S_DONE            = 6'd43;

    reg [5:0] state;

    (* ram_style = "block" *) reg [7:0] image_mem [0:IMG_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem0   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem1   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem2   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem3   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem4   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem5   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem6   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p1_mem7   [0:P1_SPATIAL_SIZE-1];
    (* ram_style = "block" *) reg [7:0] p2_mem    [0:P2_SIZE-1];

    (* rom_style = "block" *) reg signed [7:0]  w1_mem  [0:W1_SIZE-1];
    (* rom_style = "block" *) reg signed [7:0]  w2_mem  [0:W2_SIZE-1];
    (* rom_style = "block" *) reg signed [7:0]  wfc_mem [0:WFC_SIZE-1];
    (* rom_style = "distributed" *) reg signed [31:0] b1_mem  [0:7];
    (* rom_style = "distributed" *) reg signed [31:0] b2_mem  [0:15];
    (* rom_style = "distributed" *) reg signed [31:0] bfc_mem [0:9];

    integer init_idx;

    initial begin
        for (init_idx = 0; init_idx < P1_SPATIAL_SIZE; init_idx = init_idx + 1) begin
            p1_mem0[init_idx] = 8'd0;
            p1_mem1[init_idx] = 8'd0;
            p1_mem2[init_idx] = 8'd0;
            p1_mem3[init_idx] = 8'd0;
            p1_mem4[init_idx] = 8'd0;
            p1_mem5[init_idx] = 8'd0;
            p1_mem6[init_idx] = 8'd0;
            p1_mem7[init_idx] = 8'd0;
        end
        for (init_idx = 0; init_idx < P2_SIZE; init_idx = init_idx + 1) begin
            p2_mem[init_idx] = 8'd0;
        end
        $readmemh(IMAGE_MEM_FILE, image_mem);
        $readmemh(W1_MEM_FILE, w1_mem);
        $readmemh(B1_MEM_FILE, b1_mem);
        $readmemh(W2_MEM_FILE, w2_mem);
        $readmemh(B2_MEM_FILE, b2_mem);
        $readmemh(WFC_MEM_FILE, wfc_mem);
        $readmemh(BFC_MEM_FILE, bfc_mem);
    end

    reg [3:0] p1_y;
    reg [3:0] p1_x;
    reg [3:0] p1_oc;
    reg [1:0] pool_pos;
    reg [1:0] k_y;
    reg [1:0] k_x;

    reg [2:0] p2_y;
    reg [2:0] p2_x;
    reg [3:0] p2_oc;

    reg [9:0] fc_i;

    reg signed [31:0] acc;
    reg signed [31:0] p2_acc1;
    reg signed [31:0] p2_acc2;
    reg signed [31:0] p2_acc3;
    reg signed [31:0] p2_acc4;
    reg signed [31:0] p2_acc5;
    reg signed [31:0] p2_acc6;
    reg signed [31:0] p2_acc7;
    reg signed [31:0] p2_acc8;
    reg signed [31:0] p2_acc9;
    reg signed [31:0] p2_acc10;
    reg signed [31:0] p2_acc11;
    reg signed [31:0] p2_acc12;
    reg signed [31:0] p2_acc13;
    reg signed [31:0] p2_acc14;
    reg signed [31:0] p2_acc15;
    reg [7:0] pool_max;
    reg [7:0] p2_pool_max1;
    reg [7:0] p2_pool_max2;
    reg [7:0] p2_pool_max3;
    reg [7:0] p2_pool_max4;
    reg [7:0] p2_pool_max5;
    reg [7:0] p2_pool_max6;
    reg [7:0] p2_pool_max7;
    reg [7:0] p2_pool_max8;
    reg [7:0] p2_pool_max9;
    reg [7:0] p2_pool_max10;
    reg [7:0] p2_pool_max11;
    reg [7:0] p2_pool_max12;
    reg [7:0] p2_pool_max13;
    reg [7:0] p2_pool_max14;
    reg [7:0] p2_pool_max15;

    reg [9:0] img_addr;
    reg [9:0] img_addr1;
    reg [9:0] img_addr2;
    reg [9:0] img_addr3;
    reg [9:0] img_addr4;
    reg [9:0] img_addr5;
    reg [9:0] img_addr6;
    reg [9:0] img_addr7;
    reg [9:0] img_addr8;
    reg [7:0] p1_read_addr;
    reg [9:0] p2_read_addr;
    reg [6:0] w1_addr;
    reg [6:0] w1_addr1;
    reg [6:0] w1_addr2;
    reg [6:0] w1_addr3;
    reg [6:0] w1_addr4;
    reg [6:0] w1_addr5;
    reg [6:0] w1_addr6;
    reg [6:0] w1_addr7;
    reg [6:0] w1_addr8;
    reg [10:0] w2_addr0;
    reg [10:0] w2_addr1;
    reg [10:0] w2_addr2;
    reg [10:0] w2_addr3;
    reg [10:0] w2_addr4;
    reg [10:0] w2_addr5;
    reg [10:0] w2_addr6;
    reg [10:0] w2_addr7;
    reg [10:0] w2b_addr0;
    reg [10:0] w2b_addr1;
    reg [10:0] w2b_addr2;
    reg [10:0] w2b_addr3;
    reg [10:0] w2b_addr4;
    reg [10:0] w2b_addr5;
    reg [10:0] w2b_addr6;
    reg [10:0] w2b_addr7;
    reg [10:0] w2c_addr0;
    reg [10:0] w2c_addr1;
    reg [10:0] w2c_addr2;
    reg [10:0] w2c_addr3;
    reg [10:0] w2c_addr4;
    reg [10:0] w2c_addr5;
    reg [10:0] w2c_addr6;
    reg [10:0] w2c_addr7;
    reg [10:0] w2d_addr0;
    reg [10:0] w2d_addr1;
    reg [10:0] w2d_addr2;
    reg [10:0] w2d_addr3;
    reg [10:0] w2d_addr4;
    reg [10:0] w2d_addr5;
    reg [10:0] w2d_addr6;
    reg [10:0] w2d_addr7;
    reg [10:0] w2e_addr0;
    reg [10:0] w2e_addr1;
    reg [10:0] w2e_addr2;
    reg [10:0] w2e_addr3;
    reg [10:0] w2e_addr4;
    reg [10:0] w2e_addr5;
    reg [10:0] w2e_addr6;
    reg [10:0] w2e_addr7;
    reg [10:0] w2f_addr0;
    reg [10:0] w2f_addr1;
    reg [10:0] w2f_addr2;
    reg [10:0] w2f_addr3;
    reg [10:0] w2f_addr4;
    reg [10:0] w2f_addr5;
    reg [10:0] w2f_addr6;
    reg [10:0] w2f_addr7;
    reg [10:0] w2g_addr0;
    reg [10:0] w2g_addr1;
    reg [10:0] w2g_addr2;
    reg [10:0] w2g_addr3;
    reg [10:0] w2g_addr4;
    reg [10:0] w2g_addr5;
    reg [10:0] w2g_addr6;
    reg [10:0] w2g_addr7;
    reg [10:0] w2h_addr0;
    reg [10:0] w2h_addr1;
    reg [10:0] w2h_addr2;
    reg [10:0] w2h_addr3;
    reg [10:0] w2h_addr4;
    reg [10:0] w2h_addr5;
    reg [10:0] w2h_addr6;
    reg [10:0] w2h_addr7;
    reg [10:0] w2i_addr0;
    reg [10:0] w2i_addr1;
    reg [10:0] w2i_addr2;
    reg [10:0] w2i_addr3;
    reg [10:0] w2i_addr4;
    reg [10:0] w2i_addr5;
    reg [10:0] w2i_addr6;
    reg [10:0] w2i_addr7;
    reg [10:0] w2j_addr0;
    reg [10:0] w2j_addr1;
    reg [10:0] w2j_addr2;
    reg [10:0] w2j_addr3;
    reg [10:0] w2j_addr4;
    reg [10:0] w2j_addr5;
    reg [10:0] w2j_addr6;
    reg [10:0] w2j_addr7;
    reg [10:0] w2k_addr0;
    reg [10:0] w2k_addr1;
    reg [10:0] w2k_addr2;
    reg [10:0] w2k_addr3;
    reg [10:0] w2k_addr4;
    reg [10:0] w2k_addr5;
    reg [10:0] w2k_addr6;
    reg [10:0] w2k_addr7;
    reg [10:0] w2l_addr0;
    reg [10:0] w2l_addr1;
    reg [10:0] w2l_addr2;
    reg [10:0] w2l_addr3;
    reg [10:0] w2l_addr4;
    reg [10:0] w2l_addr5;
    reg [10:0] w2l_addr6;
    reg [10:0] w2l_addr7;
    reg [10:0] w2m_addr0;
    reg [10:0] w2m_addr1;
    reg [10:0] w2m_addr2;
    reg [10:0] w2m_addr3;
    reg [10:0] w2m_addr4;
    reg [10:0] w2m_addr5;
    reg [10:0] w2m_addr6;
    reg [10:0] w2m_addr7;
    reg [10:0] w2n_addr0;
    reg [10:0] w2n_addr1;
    reg [10:0] w2n_addr2;
    reg [10:0] w2n_addr3;
    reg [10:0] w2n_addr4;
    reg [10:0] w2n_addr5;
    reg [10:0] w2n_addr6;
    reg [10:0] w2n_addr7;
    reg [10:0] w2o_addr0;
    reg [10:0] w2o_addr1;
    reg [10:0] w2o_addr2;
    reg [10:0] w2o_addr3;
    reg [10:0] w2o_addr4;
    reg [10:0] w2o_addr5;
    reg [10:0] w2o_addr6;
    reg [10:0] w2o_addr7;
    reg [10:0] w2p_addr0;
    reg [10:0] w2p_addr1;
    reg [10:0] w2p_addr2;
    reg [10:0] w2p_addr3;
    reg [10:0] w2p_addr4;
    reg [10:0] w2p_addr5;
    reg [10:0] w2p_addr6;
    reg [10:0] w2p_addr7;
    reg [12:0] wfc_addr;
    reg [12:0] wfc_addr1;
    reg [12:0] wfc_addr2;
    reg [12:0] wfc_addr3;
    reg [12:0] wfc_addr4;
    reg [12:0] wfc_addr5;
    reg [12:0] wfc_addr6;
    reg [12:0] wfc_addr7;
    reg [12:0] wfc_addr8;
    reg [12:0] wfc_addr9;

    reg mac_valid;
    reg p1_valid0;
    reg p1_valid1;
    reg p1_valid2;
    reg p1_valid3;
    reg p1_valid4;
    reg p1_valid5;
    reg p1_valid6;
    reg p1_valid7;
    reg p1_valid8;
    reg [7:0] img_q;
    reg [7:0] img_q1;
    reg [7:0] img_q2;
    reg [7:0] img_q3;
    reg [7:0] img_q4;
    reg [7:0] img_q5;
    reg [7:0] img_q6;
    reg [7:0] img_q7;
    reg [7:0] img_q8;
    reg [7:0] p1_q0;
    reg [7:0] p1_q1;
    reg [7:0] p1_q2;
    reg [7:0] p1_q3;
    reg [7:0] p1_q4;
    reg [7:0] p1_q5;
    reg [7:0] p1_q6;
    reg [7:0] p1_q7;
    reg [7:0] p2_q;
    reg signed [7:0] w1_q;
    reg signed [7:0] w1_q1;
    reg signed [7:0] w1_q2;
    reg signed [7:0] w1_q3;
    reg signed [7:0] w1_q4;
    reg signed [7:0] w1_q5;
    reg signed [7:0] w1_q6;
    reg signed [7:0] w1_q7;
    reg signed [7:0] w1_q8;
    reg signed [7:0] w2_q0;
    reg signed [7:0] w2_q1;
    reg signed [7:0] w2_q2;
    reg signed [7:0] w2_q3;
    reg signed [7:0] w2_q4;
    reg signed [7:0] w2_q5;
    reg signed [7:0] w2_q6;
    reg signed [7:0] w2_q7;
    reg signed [7:0] w2b_q0;
    reg signed [7:0] w2b_q1;
    reg signed [7:0] w2b_q2;
    reg signed [7:0] w2b_q3;
    reg signed [7:0] w2b_q4;
    reg signed [7:0] w2b_q5;
    reg signed [7:0] w2b_q6;
    reg signed [7:0] w2b_q7;
    reg signed [7:0] w2c_q0;
    reg signed [7:0] w2c_q1;
    reg signed [7:0] w2c_q2;
    reg signed [7:0] w2c_q3;
    reg signed [7:0] w2c_q4;
    reg signed [7:0] w2c_q5;
    reg signed [7:0] w2c_q6;
    reg signed [7:0] w2c_q7;
    reg signed [7:0] w2d_q0;
    reg signed [7:0] w2d_q1;
    reg signed [7:0] w2d_q2;
    reg signed [7:0] w2d_q3;
    reg signed [7:0] w2d_q4;
    reg signed [7:0] w2d_q5;
    reg signed [7:0] w2d_q6;
    reg signed [7:0] w2d_q7;
    reg signed [7:0] w2e_q0;
    reg signed [7:0] w2e_q1;
    reg signed [7:0] w2e_q2;
    reg signed [7:0] w2e_q3;
    reg signed [7:0] w2e_q4;
    reg signed [7:0] w2e_q5;
    reg signed [7:0] w2e_q6;
    reg signed [7:0] w2e_q7;
    reg signed [7:0] w2f_q0;
    reg signed [7:0] w2f_q1;
    reg signed [7:0] w2f_q2;
    reg signed [7:0] w2f_q3;
    reg signed [7:0] w2f_q4;
    reg signed [7:0] w2f_q5;
    reg signed [7:0] w2f_q6;
    reg signed [7:0] w2f_q7;
    reg signed [7:0] w2g_q0;
    reg signed [7:0] w2g_q1;
    reg signed [7:0] w2g_q2;
    reg signed [7:0] w2g_q3;
    reg signed [7:0] w2g_q4;
    reg signed [7:0] w2g_q5;
    reg signed [7:0] w2g_q6;
    reg signed [7:0] w2g_q7;
    reg signed [7:0] w2h_q0;
    reg signed [7:0] w2h_q1;
    reg signed [7:0] w2h_q2;
    reg signed [7:0] w2h_q3;
    reg signed [7:0] w2h_q4;
    reg signed [7:0] w2h_q5;
    reg signed [7:0] w2h_q6;
    reg signed [7:0] w2h_q7;
    reg signed [7:0] w2i_q0;
    reg signed [7:0] w2i_q1;
    reg signed [7:0] w2i_q2;
    reg signed [7:0] w2i_q3;
    reg signed [7:0] w2i_q4;
    reg signed [7:0] w2i_q5;
    reg signed [7:0] w2i_q6;
    reg signed [7:0] w2i_q7;
    reg signed [7:0] w2j_q0;
    reg signed [7:0] w2j_q1;
    reg signed [7:0] w2j_q2;
    reg signed [7:0] w2j_q3;
    reg signed [7:0] w2j_q4;
    reg signed [7:0] w2j_q5;
    reg signed [7:0] w2j_q6;
    reg signed [7:0] w2j_q7;
    reg signed [7:0] w2k_q0;
    reg signed [7:0] w2k_q1;
    reg signed [7:0] w2k_q2;
    reg signed [7:0] w2k_q3;
    reg signed [7:0] w2k_q4;
    reg signed [7:0] w2k_q5;
    reg signed [7:0] w2k_q6;
    reg signed [7:0] w2k_q7;
    reg signed [7:0] w2l_q0;
    reg signed [7:0] w2l_q1;
    reg signed [7:0] w2l_q2;
    reg signed [7:0] w2l_q3;
    reg signed [7:0] w2l_q4;
    reg signed [7:0] w2l_q5;
    reg signed [7:0] w2l_q6;
    reg signed [7:0] w2l_q7;
    reg signed [7:0] w2m_q0;
    reg signed [7:0] w2m_q1;
    reg signed [7:0] w2m_q2;
    reg signed [7:0] w2m_q3;
    reg signed [7:0] w2m_q4;
    reg signed [7:0] w2m_q5;
    reg signed [7:0] w2m_q6;
    reg signed [7:0] w2m_q7;
    reg signed [7:0] w2n_q0;
    reg signed [7:0] w2n_q1;
    reg signed [7:0] w2n_q2;
    reg signed [7:0] w2n_q3;
    reg signed [7:0] w2n_q4;
    reg signed [7:0] w2n_q5;
    reg signed [7:0] w2n_q6;
    reg signed [7:0] w2n_q7;
    reg signed [7:0] w2o_q0;
    reg signed [7:0] w2o_q1;
    reg signed [7:0] w2o_q2;
    reg signed [7:0] w2o_q3;
    reg signed [7:0] w2o_q4;
    reg signed [7:0] w2o_q5;
    reg signed [7:0] w2o_q6;
    reg signed [7:0] w2o_q7;
    reg signed [7:0] w2p_q0;
    reg signed [7:0] w2p_q1;
    reg signed [7:0] w2p_q2;
    reg signed [7:0] w2p_q3;
    reg signed [7:0] w2p_q4;
    reg signed [7:0] w2p_q5;
    reg signed [7:0] w2p_q6;
    reg signed [7:0] w2p_q7;
    reg signed [7:0] wfc_q;
    reg signed [7:0] wfc_q1;
    reg signed [7:0] wfc_q2;
    reg signed [7:0] wfc_q3;
    reg signed [7:0] wfc_q4;
    reg signed [7:0] wfc_q5;
    reg signed [7:0] wfc_q6;
    reg signed [7:0] wfc_q7;
    reg signed [7:0] wfc_q8;
    reg signed [7:0] wfc_q9;

    wire [7:0] p1_act = relu_requant(acc, CONV1_SHIFT_VALUE);
    wire [7:0] p2_act = relu_requant(acc, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act1 = relu_requant(p2_acc1, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act2 = relu_requant(p2_acc2, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act3 = relu_requant(p2_acc3, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act4 = relu_requant(p2_acc4, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act5 = relu_requant(p2_acc5, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act6 = relu_requant(p2_acc6, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act7 = relu_requant(p2_acc7, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act8 = relu_requant(p2_acc8, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act9 = relu_requant(p2_acc9, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act10 = relu_requant(p2_acc10, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act11 = relu_requant(p2_acc11, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act12 = relu_requant(p2_acc12, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act13 = relu_requant(p2_acc13, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act14 = relu_requant(p2_acc14, CONV2_SHIFT_VALUE);
    wire [7:0] p2_act15 = relu_requant(p2_acc15, CONV2_SHIFT_VALUE);

    wire [7:0] p1_store_addr = (p1_y * P1_W) + p1_x;
    wire [9:0] p2_store_addr = (((p2_y * P2_W) + p2_x) * 16) + p2_oc;
    wire [9:0] p2_store_addr1 = p2_store_addr + 10'd1;
    wire [9:0] p2_store_addr2 = p2_store_addr + 10'd2;
    wire [9:0] p2_store_addr3 = p2_store_addr + 10'd3;
    wire [9:0] p2_store_addr4 = p2_store_addr + 10'd4;
    wire [9:0] p2_store_addr5 = p2_store_addr + 10'd5;
    wire [9:0] p2_store_addr6 = p2_store_addr + 10'd6;
    wire [9:0] p2_store_addr7 = p2_store_addr + 10'd7;
    wire [9:0] p2_store_addr8 = p2_store_addr + 10'd8;
    wire [9:0] p2_store_addr9 = p2_store_addr + 10'd9;
    wire [9:0] p2_store_addr10 = p2_store_addr + 10'd10;
    wire [9:0] p2_store_addr11 = p2_store_addr + 10'd11;
    wire [9:0] p2_store_addr12 = p2_store_addr + 10'd12;
    wire [9:0] p2_store_addr13 = p2_store_addr + 10'd13;
    wire [9:0] p2_store_addr14 = p2_store_addr + 10'd14;
    wire [9:0] p2_store_addr15 = p2_store_addr + 10'd15;
    wire [3:0] p2_oc1 = p2_oc + 4'd1;
    wire [3:0] p2_oc2 = p2_oc + 4'd2;
    wire [3:0] p2_oc3 = p2_oc + 4'd3;
    wire [3:0] p2_oc4 = p2_oc + 4'd4;
    wire [3:0] p2_oc5 = p2_oc + 4'd5;
    wire [3:0] p2_oc6 = p2_oc + 4'd6;
    wire [3:0] p2_oc7 = p2_oc + 4'd7;
    wire [3:0] p2_oc8 = p2_oc + 4'd8;
    wire [3:0] p2_oc9 = p2_oc + 4'd9;
    wire [3:0] p2_oc10 = p2_oc + 4'd10;
    wire [3:0] p2_oc11 = p2_oc + 4'd11;
    wire [3:0] p2_oc12 = p2_oc + 4'd12;
    wire [3:0] p2_oc13 = p2_oc + 4'd13;
    wire [3:0] p2_oc14 = p2_oc + 4'd14;
    wire [3:0] p2_oc15 = p2_oc + 4'd15;

    reg signed [31:0] fc_bias0;
    reg signed [31:0] fc_bias1;
    reg signed [31:0] fc_bias2;
    reg signed [31:0] fc_bias3;
    reg signed [31:0] fc_bias4;
    reg signed [31:0] fc_bias5;
    reg signed [31:0] fc_bias6;
    reg signed [31:0] fc_bias7;
    reg signed [31:0] fc_bias8;
    reg signed [31:0] fc_bias9;

    wire signed [31:0] fc_acc0;
    wire signed [31:0] fc_acc1;
    wire signed [31:0] fc_acc2;
    wire signed [31:0] fc_acc3;
    wire signed [31:0] fc_acc4;
    wire signed [31:0] fc_acc5;
    wire signed [31:0] fc_acc6;
    wire signed [31:0] fc_acc7;
    wire signed [31:0] fc_acc8;
    wire signed [31:0] fc_acc9;
    wire fc_systolic_clear = (state == S_FC_INIT);
    wire fc_systolic_valid = (state == S_FC_MUL);
    wire signed [7:0] fc_w0 = wfc_q;
    wire signed [7:0] fc_w1 = wfc_q1;
    wire signed [7:0] fc_w2 = wfc_q2;
    wire signed [7:0] fc_w3 = wfc_q3;
    wire signed [7:0] fc_w4 = wfc_q4;
    wire signed [7:0] fc_w5 = wfc_q5;
    wire signed [7:0] fc_w6 = wfc_q6;
    wire signed [7:0] fc_w7 = wfc_q7;
    wire signed [7:0] fc_w8 = wfc_q8;
    wire signed [7:0] fc_w9 = wfc_q9;

    reg signed [31:0] fc_pair01_logit;
    reg signed [31:0] fc_pair23_logit;
    reg signed [31:0] fc_pair45_logit;
    reg signed [31:0] fc_pair67_logit;
    reg signed [31:0] fc_pair89_logit;
    reg [3:0] fc_pair01_digit;
    reg [3:0] fc_pair23_digit;
    reg [3:0] fc_pair45_digit;
    reg [3:0] fc_pair67_digit;
    reg [3:0] fc_pair89_digit;
    reg signed [31:0] fc_group03_logit;
    reg signed [31:0] fc_group47_logit;
    reg [3:0] fc_group03_digit;
    reg [3:0] fc_group47_digit;

    wire signed [31:0] conv1_partial_sum;
    wire conv1_mac_valid = (state == S_P1_MUL);
    wire signed [31:0] conv2_partial_sum;
    wire signed [31:0] conv2_partial_sum1;
    wire signed [31:0] conv2_partial_sum2;
    wire signed [31:0] conv2_partial_sum3;
    wire signed [31:0] conv2_partial_sum4;
    wire signed [31:0] conv2_partial_sum5;
    wire signed [31:0] conv2_partial_sum6;
    wire signed [31:0] conv2_partial_sum7;
    wire signed [31:0] conv2_partial_sum8;
    wire signed [31:0] conv2_partial_sum9;
    wire signed [31:0] conv2_partial_sum10;
    wire signed [31:0] conv2_partial_sum11;
    wire signed [31:0] conv2_partial_sum12;
    wire signed [31:0] conv2_partial_sum13;
    wire signed [31:0] conv2_partial_sum14;
    wire signed [31:0] conv2_partial_sum15;
    wire conv2_mac_valid = (state == S_P2_MUL) && mac_valid;

    conv1_kernel9_mac conv1_mac_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv1_mac_valid),
        .valid0(p1_valid0),
        .valid1(p1_valid1),
        .valid2(p1_valid2),
        .valid3(p1_valid3),
        .valid4(p1_valid4),
        .valid5(p1_valid5),
        .valid6(p1_valid6),
        .valid7(p1_valid7),
        .valid8(p1_valid8),
        .act0(img_q),
        .act1(img_q1),
        .act2(img_q2),
        .act3(img_q3),
        .act4(img_q4),
        .act5(img_q5),
        .act6(img_q6),
        .act7(img_q7),
        .act8(img_q8),
        .weight0(w1_q),
        .weight1(w1_q1),
        .weight2(w1_q2),
        .weight3(w1_q3),
        .weight4(w1_q4),
        .weight5(w1_q5),
        .weight6(w1_q6),
        .weight7(w1_q7),
        .weight8(w1_q8),
        .partial_sum(conv1_partial_sum),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2_q0),
        .weight1(w2_q1),
        .weight2(w2_q2),
        .weight3(w2_q3),
        .weight4(w2_q4),
        .weight5(w2_q5),
        .weight6(w2_q6),
        .weight7(w2_q7),
        .partial_sum(conv2_partial_sum),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac1_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2b_q0),
        .weight1(w2b_q1),
        .weight2(w2b_q2),
        .weight3(w2b_q3),
        .weight4(w2b_q4),
        .weight5(w2b_q5),
        .weight6(w2b_q6),
        .weight7(w2b_q7),
        .partial_sum(conv2_partial_sum1),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac2_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2c_q0),
        .weight1(w2c_q1),
        .weight2(w2c_q2),
        .weight3(w2c_q3),
        .weight4(w2c_q4),
        .weight5(w2c_q5),
        .weight6(w2c_q6),
        .weight7(w2c_q7),
        .partial_sum(conv2_partial_sum2),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac3_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2d_q0),
        .weight1(w2d_q1),
        .weight2(w2d_q2),
        .weight3(w2d_q3),
        .weight4(w2d_q4),
        .weight5(w2d_q5),
        .weight6(w2d_q6),
        .weight7(w2d_q7),
        .partial_sum(conv2_partial_sum3),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac4_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2e_q0),
        .weight1(w2e_q1),
        .weight2(w2e_q2),
        .weight3(w2e_q3),
        .weight4(w2e_q4),
        .weight5(w2e_q5),
        .weight6(w2e_q6),
        .weight7(w2e_q7),
        .partial_sum(conv2_partial_sum4),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac5_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2f_q0),
        .weight1(w2f_q1),
        .weight2(w2f_q2),
        .weight3(w2f_q3),
        .weight4(w2f_q4),
        .weight5(w2f_q5),
        .weight6(w2f_q6),
        .weight7(w2f_q7),
        .partial_sum(conv2_partial_sum5),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac6_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2g_q0),
        .weight1(w2g_q1),
        .weight2(w2g_q2),
        .weight3(w2g_q3),
        .weight4(w2g_q4),
        .weight5(w2g_q5),
        .weight6(w2g_q6),
        .weight7(w2g_q7),
        .partial_sum(conv2_partial_sum6),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac7_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0),
        .act1(p1_q1),
        .act2(p1_q2),
        .act3(p1_q3),
        .act4(p1_q4),
        .act5(p1_q5),
        .act6(p1_q6),
        .act7(p1_q7),
        .weight0(w2h_q0),
        .weight1(w2h_q1),
        .weight2(w2h_q2),
        .weight3(w2h_q3),
        .weight4(w2h_q4),
        .weight5(w2h_q5),
        .weight6(w2h_q6),
        .weight7(w2h_q7),
        .partial_sum(conv2_partial_sum7),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac8_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2i_q0), .weight1(w2i_q1), .weight2(w2i_q2), .weight3(w2i_q3),
        .weight4(w2i_q4), .weight5(w2i_q5), .weight6(w2i_q6), .weight7(w2i_q7),
        .partial_sum(conv2_partial_sum8),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac9_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2j_q0), .weight1(w2j_q1), .weight2(w2j_q2), .weight3(w2j_q3),
        .weight4(w2j_q4), .weight5(w2j_q5), .weight6(w2j_q6), .weight7(w2j_q7),
        .partial_sum(conv2_partial_sum9),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac10_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2k_q0), .weight1(w2k_q1), .weight2(w2k_q2), .weight3(w2k_q3),
        .weight4(w2k_q4), .weight5(w2k_q5), .weight6(w2k_q6), .weight7(w2k_q7),
        .partial_sum(conv2_partial_sum10),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac11_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2l_q0), .weight1(w2l_q1), .weight2(w2l_q2), .weight3(w2l_q3),
        .weight4(w2l_q4), .weight5(w2l_q5), .weight6(w2l_q6), .weight7(w2l_q7),
        .partial_sum(conv2_partial_sum11),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac12_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2m_q0), .weight1(w2m_q1), .weight2(w2m_q2), .weight3(w2m_q3),
        .weight4(w2m_q4), .weight5(w2m_q5), .weight6(w2m_q6), .weight7(w2m_q7),
        .partial_sum(conv2_partial_sum12),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac13_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2n_q0), .weight1(w2n_q1), .weight2(w2n_q2), .weight3(w2n_q3),
        .weight4(w2n_q4), .weight5(w2n_q5), .weight6(w2n_q6), .weight7(w2n_q7),
        .partial_sum(conv2_partial_sum13),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac14_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2o_q0), .weight1(w2o_q1), .weight2(w2o_q2), .weight3(w2o_q3),
        .weight4(w2o_q4), .weight5(w2o_q5), .weight6(w2o_q6), .weight7(w2o_q7),
        .partial_sum(conv2_partial_sum14),
        .valid_out()
    );

    conv2_channel8_mac conv2_mac15_inst (
        .clk(clk),
        .rst(rst),
        .valid(conv2_mac_valid),
        .act0(p1_q0), .act1(p1_q1), .act2(p1_q2), .act3(p1_q3),
        .act4(p1_q4), .act5(p1_q5), .act6(p1_q6), .act7(p1_q7),
        .weight0(w2p_q0), .weight1(w2p_q1), .weight2(w2p_q2), .weight3(w2p_q3),
        .weight4(w2p_q4), .weight5(w2p_q5), .weight6(w2p_q6), .weight7(w2p_q7),
        .partial_sum(conv2_partial_sum15),
        .valid_out()
    );

    fc_systolic10_mac fc_systolic_inst (
        .clk(clk),
        .rst(rst),
        .clear(fc_systolic_clear),
        .valid(fc_systolic_valid),
        .activation(p2_q),
        .weight0(fc_w0),
        .weight1(fc_w1),
        .weight2(fc_w2),
        .weight3(fc_w3),
        .weight4(fc_w4),
        .weight5(fc_w5),
        .weight6(fc_w6),
        .weight7(fc_w7),
        .weight8(fc_w8),
        .weight9(fc_w9),
        .bias0(fc_bias0),
        .bias1(fc_bias1),
        .bias2(fc_bias2),
        .bias3(fc_bias3),
        .bias4(fc_bias4),
        .bias5(fc_bias5),
        .bias6(fc_bias6),
        .bias7(fc_bias7),
        .bias8(fc_bias8),
        .bias9(fc_bias9),
        .acc0(fc_acc0),
        .acc1(fc_acc1),
        .acc2(fc_acc2),
        .acc3(fc_acc3),
        .acc4(fc_acc4),
        .acc5(fc_acc5),
        .acc6(fc_acc6),
        .acc7(fc_acc7),
        .acc8(fc_acc8),
        .acc9(fc_acc9)
    );

    function [7:0] relu_requant;
        input signed [31:0] value;
        input [4:0] shift;
        reg signed [31:0] shifted;
        begin
            if (value <= 0) begin
                relu_requant = 8'd0;
            end else begin
                shifted = value >>> shift;
                relu_requant = (shifted > 32'sd255) ? 8'd255 : shifted[7:0];
            end
        end
    endfunction

    function signed [31:0] fc_bias_for;
        input [3:0] cls;
        begin
            if (cls <= 4'd9) begin
                fc_bias_for = bfc_mem[cls];
            end else begin
                fc_bias_for = 32'sd0;
            end
        end
    endfunction

    function p1_valid;
        input [3:0] py;
        input [3:0] px;
        input [1:0] pp;
        input [1:0] ky;
        input [1:0] kx;
        integer sy;
        integer sx;
        begin
            sy = (py * 2) + pp[1] + ky - 1;
            sx = (px * 2) + pp[0] + kx - 1;
            p1_valid = (sy >= 0 && sy < IMG_W && sx >= 0 && sx < IMG_W);
        end
    endfunction

    function [9:0] p1_image_addr;
        input [3:0] py;
        input [3:0] px;
        input [1:0] pp;
        input [1:0] ky;
        input [1:0] kx;
        integer sy;
        integer sx;
        begin
            sy = (py * 2) + pp[1] + ky - 1;
            sx = (px * 2) + pp[0] + kx - 1;
            p1_image_addr = (sy * IMG_W) + sx;
        end
    endfunction

    function [6:0] p1_weight_addr;
        input [3:0] oc;
        input [1:0] ky;
        input [1:0] kx;
        begin
            p1_weight_addr = (oc * 9) + (ky * 3) + kx;
        end
    endfunction

    function p2_valid;
        input [2:0] py;
        input [2:0] px;
        input [1:0] pp;
        input [1:0] ky;
        input [1:0] kx;
        integer sy;
        integer sx;
        begin
            sy = (py * 2) + pp[1] + ky - 1;
            sx = (px * 2) + pp[0] + kx - 1;
            p2_valid = (sy >= 0 && sy < P1_W && sx >= 0 && sx < P1_W);
        end
    endfunction

    function [7:0] p2_p1_spatial_addr;
        input [2:0] py;
        input [2:0] px;
        input [1:0] pp;
        input [1:0] ky;
        input [1:0] kx;
        integer sy;
        integer sx;
        begin
            sy = (py * 2) + pp[1] + ky - 1;
            sx = (px * 2) + pp[0] + kx - 1;
            p2_p1_spatial_addr = (sy * P1_W) + sx;
        end
    endfunction

    function [10:0] p2_weight_addr;
        input [3:0] oc;
        input [3:0] ic;
        input [1:0] ky;
        input [1:0] kx;
        begin
            p2_weight_addr = (((oc * 8) + ic) * 9) + (ky * 3) + kx;
        end
    endfunction

    function [12:0] fc_weight_addr;
        input [3:0] cls;
        input [9:0] idx;
        begin
            fc_weight_addr = (cls * P2_SIZE) + idx;
        end
    endfunction

    always @(posedge clk) begin
        if (load_we && !busy) begin
            image_mem[load_addr] <= load_data;
        end

        img_q <= image_mem[img_addr];
        img_q1 <= image_mem[img_addr1];
        img_q2 <= image_mem[img_addr2];
        img_q3 <= image_mem[img_addr3];
        img_q4 <= image_mem[img_addr4];
        img_q5 <= image_mem[img_addr5];
        img_q6 <= image_mem[img_addr6];
        img_q7 <= image_mem[img_addr7];
        img_q8 <= image_mem[img_addr8];
        p1_q0 <= p1_mem0[p1_read_addr];
        p1_q1 <= p1_mem1[p1_read_addr];
        p1_q2 <= p1_mem2[p1_read_addr];
        p1_q3 <= p1_mem3[p1_read_addr];
        p1_q4 <= p1_mem4[p1_read_addr];
        p1_q5 <= p1_mem5[p1_read_addr];
        p1_q6 <= p1_mem6[p1_read_addr];
        p1_q7 <= p1_mem7[p1_read_addr];
        p2_q <= p2_mem[p2_read_addr];
        w1_q <= w1_mem[w1_addr];
        w1_q1 <= w1_mem[w1_addr1];
        w1_q2 <= w1_mem[w1_addr2];
        w1_q3 <= w1_mem[w1_addr3];
        w1_q4 <= w1_mem[w1_addr4];
        w1_q5 <= w1_mem[w1_addr5];
        w1_q6 <= w1_mem[w1_addr6];
        w1_q7 <= w1_mem[w1_addr7];
        w1_q8 <= w1_mem[w1_addr8];
        w2_q0 <= w2_mem[w2_addr0];
        w2_q1 <= w2_mem[w2_addr1];
        w2_q2 <= w2_mem[w2_addr2];
        w2_q3 <= w2_mem[w2_addr3];
        w2_q4 <= w2_mem[w2_addr4];
        w2_q5 <= w2_mem[w2_addr5];
        w2_q6 <= w2_mem[w2_addr6];
        w2_q7 <= w2_mem[w2_addr7];
        w2b_q0 <= w2_mem[w2b_addr0];
        w2b_q1 <= w2_mem[w2b_addr1];
        w2b_q2 <= w2_mem[w2b_addr2];
        w2b_q3 <= w2_mem[w2b_addr3];
        w2b_q4 <= w2_mem[w2b_addr4];
        w2b_q5 <= w2_mem[w2b_addr5];
        w2b_q6 <= w2_mem[w2b_addr6];
        w2b_q7 <= w2_mem[w2b_addr7];
        w2c_q0 <= w2_mem[w2c_addr0];
        w2c_q1 <= w2_mem[w2c_addr1];
        w2c_q2 <= w2_mem[w2c_addr2];
        w2c_q3 <= w2_mem[w2c_addr3];
        w2c_q4 <= w2_mem[w2c_addr4];
        w2c_q5 <= w2_mem[w2c_addr5];
        w2c_q6 <= w2_mem[w2c_addr6];
        w2c_q7 <= w2_mem[w2c_addr7];
        w2d_q0 <= w2_mem[w2d_addr0];
        w2d_q1 <= w2_mem[w2d_addr1];
        w2d_q2 <= w2_mem[w2d_addr2];
        w2d_q3 <= w2_mem[w2d_addr3];
        w2d_q4 <= w2_mem[w2d_addr4];
        w2d_q5 <= w2_mem[w2d_addr5];
        w2d_q6 <= w2_mem[w2d_addr6];
        w2d_q7 <= w2_mem[w2d_addr7];
        w2e_q0 <= w2_mem[w2e_addr0];
        w2e_q1 <= w2_mem[w2e_addr1];
        w2e_q2 <= w2_mem[w2e_addr2];
        w2e_q3 <= w2_mem[w2e_addr3];
        w2e_q4 <= w2_mem[w2e_addr4];
        w2e_q5 <= w2_mem[w2e_addr5];
        w2e_q6 <= w2_mem[w2e_addr6];
        w2e_q7 <= w2_mem[w2e_addr7];
        w2f_q0 <= w2_mem[w2f_addr0];
        w2f_q1 <= w2_mem[w2f_addr1];
        w2f_q2 <= w2_mem[w2f_addr2];
        w2f_q3 <= w2_mem[w2f_addr3];
        w2f_q4 <= w2_mem[w2f_addr4];
        w2f_q5 <= w2_mem[w2f_addr5];
        w2f_q6 <= w2_mem[w2f_addr6];
        w2f_q7 <= w2_mem[w2f_addr7];
        w2g_q0 <= w2_mem[w2g_addr0];
        w2g_q1 <= w2_mem[w2g_addr1];
        w2g_q2 <= w2_mem[w2g_addr2];
        w2g_q3 <= w2_mem[w2g_addr3];
        w2g_q4 <= w2_mem[w2g_addr4];
        w2g_q5 <= w2_mem[w2g_addr5];
        w2g_q6 <= w2_mem[w2g_addr6];
        w2g_q7 <= w2_mem[w2g_addr7];
        w2h_q0 <= w2_mem[w2h_addr0];
        w2h_q1 <= w2_mem[w2h_addr1];
        w2h_q2 <= w2_mem[w2h_addr2];
        w2h_q3 <= w2_mem[w2h_addr3];
        w2h_q4 <= w2_mem[w2h_addr4];
        w2h_q5 <= w2_mem[w2h_addr5];
        w2h_q6 <= w2_mem[w2h_addr6];
        w2h_q7 <= w2_mem[w2h_addr7];
        w2i_q0 <= w2_mem[w2i_addr0];
        w2i_q1 <= w2_mem[w2i_addr1];
        w2i_q2 <= w2_mem[w2i_addr2];
        w2i_q3 <= w2_mem[w2i_addr3];
        w2i_q4 <= w2_mem[w2i_addr4];
        w2i_q5 <= w2_mem[w2i_addr5];
        w2i_q6 <= w2_mem[w2i_addr6];
        w2i_q7 <= w2_mem[w2i_addr7];
        w2j_q0 <= w2_mem[w2j_addr0];
        w2j_q1 <= w2_mem[w2j_addr1];
        w2j_q2 <= w2_mem[w2j_addr2];
        w2j_q3 <= w2_mem[w2j_addr3];
        w2j_q4 <= w2_mem[w2j_addr4];
        w2j_q5 <= w2_mem[w2j_addr5];
        w2j_q6 <= w2_mem[w2j_addr6];
        w2j_q7 <= w2_mem[w2j_addr7];
        w2k_q0 <= w2_mem[w2k_addr0];
        w2k_q1 <= w2_mem[w2k_addr1];
        w2k_q2 <= w2_mem[w2k_addr2];
        w2k_q3 <= w2_mem[w2k_addr3];
        w2k_q4 <= w2_mem[w2k_addr4];
        w2k_q5 <= w2_mem[w2k_addr5];
        w2k_q6 <= w2_mem[w2k_addr6];
        w2k_q7 <= w2_mem[w2k_addr7];
        w2l_q0 <= w2_mem[w2l_addr0];
        w2l_q1 <= w2_mem[w2l_addr1];
        w2l_q2 <= w2_mem[w2l_addr2];
        w2l_q3 <= w2_mem[w2l_addr3];
        w2l_q4 <= w2_mem[w2l_addr4];
        w2l_q5 <= w2_mem[w2l_addr5];
        w2l_q6 <= w2_mem[w2l_addr6];
        w2l_q7 <= w2_mem[w2l_addr7];
        w2m_q0 <= w2_mem[w2m_addr0];
        w2m_q1 <= w2_mem[w2m_addr1];
        w2m_q2 <= w2_mem[w2m_addr2];
        w2m_q3 <= w2_mem[w2m_addr3];
        w2m_q4 <= w2_mem[w2m_addr4];
        w2m_q5 <= w2_mem[w2m_addr5];
        w2m_q6 <= w2_mem[w2m_addr6];
        w2m_q7 <= w2_mem[w2m_addr7];
        w2n_q0 <= w2_mem[w2n_addr0];
        w2n_q1 <= w2_mem[w2n_addr1];
        w2n_q2 <= w2_mem[w2n_addr2];
        w2n_q3 <= w2_mem[w2n_addr3];
        w2n_q4 <= w2_mem[w2n_addr4];
        w2n_q5 <= w2_mem[w2n_addr5];
        w2n_q6 <= w2_mem[w2n_addr6];
        w2n_q7 <= w2_mem[w2n_addr7];
        w2o_q0 <= w2_mem[w2o_addr0];
        w2o_q1 <= w2_mem[w2o_addr1];
        w2o_q2 <= w2_mem[w2o_addr2];
        w2o_q3 <= w2_mem[w2o_addr3];
        w2o_q4 <= w2_mem[w2o_addr4];
        w2o_q5 <= w2_mem[w2o_addr5];
        w2o_q6 <= w2_mem[w2o_addr6];
        w2o_q7 <= w2_mem[w2o_addr7];
        w2p_q0 <= w2_mem[w2p_addr0];
        w2p_q1 <= w2_mem[w2p_addr1];
        w2p_q2 <= w2_mem[w2p_addr2];
        w2p_q3 <= w2_mem[w2p_addr3];
        w2p_q4 <= w2_mem[w2p_addr4];
        w2p_q5 <= w2_mem[w2p_addr5];
        w2p_q6 <= w2_mem[w2p_addr6];
        w2p_q7 <= w2_mem[w2p_addr7];
        wfc_q <= wfc_mem[wfc_addr];
        wfc_q1 <= wfc_mem[wfc_addr1];
        wfc_q2 <= wfc_mem[wfc_addr2];
        wfc_q3 <= wfc_mem[wfc_addr3];
        wfc_q4 <= wfc_mem[wfc_addr4];
        wfc_q5 <= wfc_mem[wfc_addr5];
        wfc_q6 <= wfc_mem[wfc_addr6];
        wfc_q7 <= wfc_mem[wfc_addr7];
        wfc_q8 <= wfc_mem[wfc_addr8];
        wfc_q9 <= wfc_mem[wfc_addr9];
    end

    always @(posedge clk) begin
        if (rst) begin
            state <= S_IDLE;
            busy <= 1'b0;
            done <= 1'b0;
            predicted_digit <= 4'd0;
            cycle_count <= 32'd0;
            conv1_cycle_count <= 32'd0;
            conv2_cycle_count <= 32'd0;
            fc_cycle_count <= 32'd0;
            p1_y <= 4'd0;
            p1_x <= 4'd0;
            p1_oc <= 4'd0;
            p2_y <= 3'd0;
            p2_x <= 3'd0;
            p2_oc <= 4'd0;
            pool_pos <= 2'd0;
            k_y <= 2'd0;
            k_x <= 2'd0;
            fc_i <= 10'd0;
            fc_bias0 <= bfc_mem[0];
            fc_bias1 <= bfc_mem[1];
            fc_bias2 <= bfc_mem[2];
            fc_bias3 <= bfc_mem[3];
            fc_bias4 <= bfc_mem[4];
            fc_bias5 <= bfc_mem[5];
            fc_bias6 <= bfc_mem[6];
            fc_bias7 <= bfc_mem[7];
            fc_bias8 <= bfc_mem[8];
            fc_bias9 <= bfc_mem[9];
            acc <= 32'sd0;
            p2_acc1 <= 32'sd0;
            p2_acc2 <= 32'sd0;
            p2_acc3 <= 32'sd0;
            p2_acc4 <= 32'sd0;
            p2_acc5 <= 32'sd0;
            p2_acc6 <= 32'sd0;
            p2_acc7 <= 32'sd0;
            p2_acc8 <= 32'sd0;
            p2_acc9 <= 32'sd0;
            p2_acc10 <= 32'sd0;
            p2_acc11 <= 32'sd0;
            p2_acc12 <= 32'sd0;
            p2_acc13 <= 32'sd0;
            p2_acc14 <= 32'sd0;
            p2_acc15 <= 32'sd0;
            pool_max <= 8'd0;
            p2_pool_max1 <= 8'd0;
            p2_pool_max2 <= 8'd0;
            p2_pool_max3 <= 8'd0;
            p2_pool_max4 <= 8'd0;
            p2_pool_max5 <= 8'd0;
            p2_pool_max6 <= 8'd0;
            p2_pool_max7 <= 8'd0;
            p2_pool_max8 <= 8'd0;
            p2_pool_max9 <= 8'd0;
            p2_pool_max10 <= 8'd0;
            p2_pool_max11 <= 8'd0;
            p2_pool_max12 <= 8'd0;
            p2_pool_max13 <= 8'd0;
            p2_pool_max14 <= 8'd0;
            p2_pool_max15 <= 8'd0;
            fc_pair01_logit <= LOGIT_MIN;
            fc_pair23_logit <= LOGIT_MIN;
            fc_pair45_logit <= LOGIT_MIN;
            fc_pair67_logit <= LOGIT_MIN;
            fc_pair89_logit <= LOGIT_MIN;
            fc_pair01_digit <= 4'd0;
            fc_pair23_digit <= 4'd0;
            fc_pair45_digit <= 4'd0;
            fc_pair67_digit <= 4'd0;
            fc_pair89_digit <= 4'd0;
            fc_group03_logit <= LOGIT_MIN;
            fc_group47_logit <= LOGIT_MIN;
            fc_group03_digit <= 4'd0;
            fc_group47_digit <= 4'd0;
            img_addr <= 10'd0;
            img_addr1 <= 10'd0;
            img_addr2 <= 10'd0;
            img_addr3 <= 10'd0;
            img_addr4 <= 10'd0;
            img_addr5 <= 10'd0;
            img_addr6 <= 10'd0;
            img_addr7 <= 10'd0;
            img_addr8 <= 10'd0;
            p1_read_addr <= 8'd0;
            p2_read_addr <= 10'd0;
            w1_addr <= 7'd0;
            w1_addr1 <= 7'd0;
            w1_addr2 <= 7'd0;
            w1_addr3 <= 7'd0;
            w1_addr4 <= 7'd0;
            w1_addr5 <= 7'd0;
            w1_addr6 <= 7'd0;
            w1_addr7 <= 7'd0;
            w1_addr8 <= 7'd0;
            w2_addr0 <= 11'd0;
            w2_addr1 <= 11'd0;
            w2_addr2 <= 11'd0;
            w2_addr3 <= 11'd0;
            w2_addr4 <= 11'd0;
            w2_addr5 <= 11'd0;
            w2_addr6 <= 11'd0;
            w2_addr7 <= 11'd0;
            w2b_addr0 <= 11'd0;
            w2b_addr1 <= 11'd0;
            w2b_addr2 <= 11'd0;
            w2b_addr3 <= 11'd0;
            w2b_addr4 <= 11'd0;
            w2b_addr5 <= 11'd0;
            w2b_addr6 <= 11'd0;
            w2b_addr7 <= 11'd0;
            w2c_addr0 <= 11'd0;
            w2c_addr1 <= 11'd0;
            w2c_addr2 <= 11'd0;
            w2c_addr3 <= 11'd0;
            w2c_addr4 <= 11'd0;
            w2c_addr5 <= 11'd0;
            w2c_addr6 <= 11'd0;
            w2c_addr7 <= 11'd0;
            w2d_addr0 <= 11'd0;
            w2d_addr1 <= 11'd0;
            w2d_addr2 <= 11'd0;
            w2d_addr3 <= 11'd0;
            w2d_addr4 <= 11'd0;
            w2d_addr5 <= 11'd0;
            w2d_addr6 <= 11'd0;
            w2d_addr7 <= 11'd0;
            w2e_addr0 <= 11'd0;
            w2e_addr1 <= 11'd0;
            w2e_addr2 <= 11'd0;
            w2e_addr3 <= 11'd0;
            w2e_addr4 <= 11'd0;
            w2e_addr5 <= 11'd0;
            w2e_addr6 <= 11'd0;
            w2e_addr7 <= 11'd0;
            w2f_addr0 <= 11'd0;
            w2f_addr1 <= 11'd0;
            w2f_addr2 <= 11'd0;
            w2f_addr3 <= 11'd0;
            w2f_addr4 <= 11'd0;
            w2f_addr5 <= 11'd0;
            w2f_addr6 <= 11'd0;
            w2f_addr7 <= 11'd0;
            w2g_addr0 <= 11'd0;
            w2g_addr1 <= 11'd0;
            w2g_addr2 <= 11'd0;
            w2g_addr3 <= 11'd0;
            w2g_addr4 <= 11'd0;
            w2g_addr5 <= 11'd0;
            w2g_addr6 <= 11'd0;
            w2g_addr7 <= 11'd0;
            w2h_addr0 <= 11'd0;
            w2h_addr1 <= 11'd0;
            w2h_addr2 <= 11'd0;
            w2h_addr3 <= 11'd0;
            w2h_addr4 <= 11'd0;
            w2h_addr5 <= 11'd0;
            w2h_addr6 <= 11'd0;
            w2h_addr7 <= 11'd0;
            w2i_addr0 <= 11'd0;
            w2i_addr1 <= 11'd0;
            w2i_addr2 <= 11'd0;
            w2i_addr3 <= 11'd0;
            w2i_addr4 <= 11'd0;
            w2i_addr5 <= 11'd0;
            w2i_addr6 <= 11'd0;
            w2i_addr7 <= 11'd0;
            w2j_addr0 <= 11'd0;
            w2j_addr1 <= 11'd0;
            w2j_addr2 <= 11'd0;
            w2j_addr3 <= 11'd0;
            w2j_addr4 <= 11'd0;
            w2j_addr5 <= 11'd0;
            w2j_addr6 <= 11'd0;
            w2j_addr7 <= 11'd0;
            w2k_addr0 <= 11'd0;
            w2k_addr1 <= 11'd0;
            w2k_addr2 <= 11'd0;
            w2k_addr3 <= 11'd0;
            w2k_addr4 <= 11'd0;
            w2k_addr5 <= 11'd0;
            w2k_addr6 <= 11'd0;
            w2k_addr7 <= 11'd0;
            w2l_addr0 <= 11'd0;
            w2l_addr1 <= 11'd0;
            w2l_addr2 <= 11'd0;
            w2l_addr3 <= 11'd0;
            w2l_addr4 <= 11'd0;
            w2l_addr5 <= 11'd0;
            w2l_addr6 <= 11'd0;
            w2l_addr7 <= 11'd0;
            w2m_addr0 <= 11'd0;
            w2m_addr1 <= 11'd0;
            w2m_addr2 <= 11'd0;
            w2m_addr3 <= 11'd0;
            w2m_addr4 <= 11'd0;
            w2m_addr5 <= 11'd0;
            w2m_addr6 <= 11'd0;
            w2m_addr7 <= 11'd0;
            w2n_addr0 <= 11'd0;
            w2n_addr1 <= 11'd0;
            w2n_addr2 <= 11'd0;
            w2n_addr3 <= 11'd0;
            w2n_addr4 <= 11'd0;
            w2n_addr5 <= 11'd0;
            w2n_addr6 <= 11'd0;
            w2n_addr7 <= 11'd0;
            w2o_addr0 <= 11'd0;
            w2o_addr1 <= 11'd0;
            w2o_addr2 <= 11'd0;
            w2o_addr3 <= 11'd0;
            w2o_addr4 <= 11'd0;
            w2o_addr5 <= 11'd0;
            w2o_addr6 <= 11'd0;
            w2o_addr7 <= 11'd0;
            w2p_addr0 <= 11'd0;
            w2p_addr1 <= 11'd0;
            w2p_addr2 <= 11'd0;
            w2p_addr3 <= 11'd0;
            w2p_addr4 <= 11'd0;
            w2p_addr5 <= 11'd0;
            w2p_addr6 <= 11'd0;
            w2p_addr7 <= 11'd0;
            wfc_addr <= 13'd0;
            wfc_addr1 <= 13'd0;
            wfc_addr2 <= 13'd0;
            wfc_addr3 <= 13'd0;
            wfc_addr4 <= 13'd0;
            wfc_addr5 <= 13'd0;
            wfc_addr6 <= 13'd0;
            wfc_addr7 <= 13'd0;
            wfc_addr8 <= 13'd0;
            wfc_addr9 <= 13'd0;
            mac_valid <= 1'b0;
            p1_valid0 <= 1'b0;
            p1_valid1 <= 1'b0;
            p1_valid2 <= 1'b0;
            p1_valid3 <= 1'b0;
            p1_valid4 <= 1'b0;
            p1_valid5 <= 1'b0;
            p1_valid6 <= 1'b0;
            p1_valid7 <= 1'b0;
            p1_valid8 <= 1'b0;
        end else begin
            if (state != S_IDLE && state != S_DONE) begin
                cycle_count <= cycle_count + 32'd1;
            end
            if (state >= S_P1_INIT && state <= S_P1_STORE) begin
                conv1_cycle_count <= conv1_cycle_count + 32'd1;
            end
            if (state >= S_P2_INIT && state <= S_P2_STORE15) begin
                conv2_cycle_count <= conv2_cycle_count + 32'd1;
            end
            if (state >= S_FC_INIT && state <= S_FC_CLASS_DONE) begin
                fc_cycle_count <= fc_cycle_count + 32'd1;
            end
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    done <= 1'b0;
                    mac_valid <= 1'b0;
                    if (start) begin
                        cycle_count <= 32'd0;
                        conv1_cycle_count <= 32'd0;
                        conv2_cycle_count <= 32'd0;
                        fc_cycle_count <= 32'd0;
                        busy <= 1'b1;
                        p1_y <= 4'd0;
                        p1_x <= 4'd0;
                        p1_oc <= 4'd0;
                        state <= S_P1_INIT;
                    end
                end

                S_P1_INIT: begin
                    pool_max <= 8'd0;
                    pool_pos <= 2'd0;
                    state <= S_P1_CONV_INIT;
                end

                S_P1_CONV_INIT: begin
                    acc <= b1_mem[p1_oc];
                    k_y <= 2'd0;
                    k_x <= 2'd0;
                    state <= S_P1_ADDR;
                end

                S_P1_ADDR: begin
                    p1_valid0 <= p1_valid(p1_y, p1_x, pool_pos, 2'd0, 2'd0);
                    p1_valid1 <= p1_valid(p1_y, p1_x, pool_pos, 2'd0, 2'd1);
                    p1_valid2 <= p1_valid(p1_y, p1_x, pool_pos, 2'd0, 2'd2);
                    p1_valid3 <= p1_valid(p1_y, p1_x, pool_pos, 2'd1, 2'd0);
                    p1_valid4 <= p1_valid(p1_y, p1_x, pool_pos, 2'd1, 2'd1);
                    p1_valid5 <= p1_valid(p1_y, p1_x, pool_pos, 2'd1, 2'd2);
                    p1_valid6 <= p1_valid(p1_y, p1_x, pool_pos, 2'd2, 2'd0);
                    p1_valid7 <= p1_valid(p1_y, p1_x, pool_pos, 2'd2, 2'd1);
                    p1_valid8 <= p1_valid(p1_y, p1_x, pool_pos, 2'd2, 2'd2);
                    img_addr <= p1_valid(p1_y, p1_x, pool_pos, 2'd0, 2'd0) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd0, 2'd0) : 10'd0;
                    img_addr1 <= p1_valid(p1_y, p1_x, pool_pos, 2'd0, 2'd1) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd0, 2'd1) : 10'd0;
                    img_addr2 <= p1_valid(p1_y, p1_x, pool_pos, 2'd0, 2'd2) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd0, 2'd2) : 10'd0;
                    img_addr3 <= p1_valid(p1_y, p1_x, pool_pos, 2'd1, 2'd0) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd1, 2'd0) : 10'd0;
                    img_addr4 <= p1_valid(p1_y, p1_x, pool_pos, 2'd1, 2'd1) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd1, 2'd1) : 10'd0;
                    img_addr5 <= p1_valid(p1_y, p1_x, pool_pos, 2'd1, 2'd2) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd1, 2'd2) : 10'd0;
                    img_addr6 <= p1_valid(p1_y, p1_x, pool_pos, 2'd2, 2'd0) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd2, 2'd0) : 10'd0;
                    img_addr7 <= p1_valid(p1_y, p1_x, pool_pos, 2'd2, 2'd1) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd2, 2'd1) : 10'd0;
                    img_addr8 <= p1_valid(p1_y, p1_x, pool_pos, 2'd2, 2'd2) ? p1_image_addr(p1_y, p1_x, pool_pos, 2'd2, 2'd2) : 10'd0;
                    w1_addr <= p1_weight_addr(p1_oc, 2'd0, 2'd0);
                    w1_addr1 <= p1_weight_addr(p1_oc, 2'd0, 2'd1);
                    w1_addr2 <= p1_weight_addr(p1_oc, 2'd0, 2'd2);
                    w1_addr3 <= p1_weight_addr(p1_oc, 2'd1, 2'd0);
                    w1_addr4 <= p1_weight_addr(p1_oc, 2'd1, 2'd1);
                    w1_addr5 <= p1_weight_addr(p1_oc, 2'd1, 2'd2);
                    w1_addr6 <= p1_weight_addr(p1_oc, 2'd2, 2'd0);
                    w1_addr7 <= p1_weight_addr(p1_oc, 2'd2, 2'd1);
                    w1_addr8 <= p1_weight_addr(p1_oc, 2'd2, 2'd2);
                    state <= S_P1_READ;
                end

                S_P1_READ: begin
                    state <= S_P1_MUL;
                end

                S_P1_MUL: begin
                    state <= S_P1_REDUCE0;
                end

                S_P1_REDUCE0: begin
                    state <= S_P1_REDUCE1;
                end

                S_P1_REDUCE1: begin
                    state <= S_P1_ACC;
                end

                S_P1_ACC: begin
                    acc <= acc + conv1_partial_sum;
                    p1_valid0 <= 1'b0;
                    p1_valid1 <= 1'b0;
                    p1_valid2 <= 1'b0;
                    p1_valid3 <= 1'b0;
                    p1_valid4 <= 1'b0;
                    p1_valid5 <= 1'b0;
                    p1_valid6 <= 1'b0;
                    p1_valid7 <= 1'b0;
                    p1_valid8 <= 1'b0;
                    state <= S_P1_POOL;
                end

                S_P1_POOL: begin
                    if (p1_act > pool_max) begin
                        pool_max <= p1_act;
                    end

                    if (pool_pos == 2'd3) begin
                        state <= S_P1_STORE;
                    end else begin
                        pool_pos <= pool_pos + 2'd1;
                        state <= S_P1_CONV_INIT;
                    end
                end

                S_P1_STORE: begin
                    case (p1_oc)
                        4'd0: p1_mem0[p1_store_addr] <= pool_max;
                        4'd1: p1_mem1[p1_store_addr] <= pool_max;
                        4'd2: p1_mem2[p1_store_addr] <= pool_max;
                        4'd3: p1_mem3[p1_store_addr] <= pool_max;
                        4'd4: p1_mem4[p1_store_addr] <= pool_max;
                        4'd5: p1_mem5[p1_store_addr] <= pool_max;
                        4'd6: p1_mem6[p1_store_addr] <= pool_max;
                        default: p1_mem7[p1_store_addr] <= pool_max;
                    endcase
                    if (p1_oc == 4'd7) begin
                        p1_oc <= 4'd0;
                        if (p1_x == 4'd13) begin
                            p1_x <= 4'd0;
                            if (p1_y == 4'd13) begin
                                p1_y <= 4'd0;
                                p2_y <= 3'd0;
                                p2_x <= 3'd0;
                                p2_oc <= 4'd0;
                                state <= S_P2_INIT;
                            end else begin
                                p1_y <= p1_y + 4'd1;
                                state <= S_P1_INIT;
                            end
                        end else begin
                            p1_x <= p1_x + 4'd1;
                            state <= S_P1_INIT;
                        end
                    end else begin
                        p1_oc <= p1_oc + 4'd1;
                        state <= S_P1_INIT;
                    end
                end

                S_P2_INIT: begin
                    pool_max <= 8'd0;
                    p2_pool_max1 <= 8'd0;
                    p2_pool_max2 <= 8'd0;
                    p2_pool_max3 <= 8'd0;
                    p2_pool_max4 <= 8'd0;
                    p2_pool_max5 <= 8'd0;
                    p2_pool_max6 <= 8'd0;
                    p2_pool_max7 <= 8'd0;
                    p2_pool_max8 <= 8'd0;
                    p2_pool_max9 <= 8'd0;
                    p2_pool_max10 <= 8'd0;
                    p2_pool_max11 <= 8'd0;
                    p2_pool_max12 <= 8'd0;
                    p2_pool_max13 <= 8'd0;
                    p2_pool_max14 <= 8'd0;
                    p2_pool_max15 <= 8'd0;
                    pool_pos <= 2'd0;
                    state <= S_P2_CONV_INIT;
                end

                S_P2_CONV_INIT: begin
                    acc <= b2_mem[p2_oc];
                    p2_acc1 <= b2_mem[p2_oc1];
                    p2_acc2 <= b2_mem[p2_oc2];
                    p2_acc3 <= b2_mem[p2_oc3];
                    p2_acc4 <= b2_mem[p2_oc4];
                    p2_acc5 <= b2_mem[p2_oc5];
                    p2_acc6 <= b2_mem[p2_oc6];
                    p2_acc7 <= b2_mem[p2_oc7];
                    p2_acc8 <= b2_mem[p2_oc8];
                    p2_acc9 <= b2_mem[p2_oc9];
                    p2_acc10 <= b2_mem[p2_oc10];
                    p2_acc11 <= b2_mem[p2_oc11];
                    p2_acc12 <= b2_mem[p2_oc12];
                    p2_acc13 <= b2_mem[p2_oc13];
                    p2_acc14 <= b2_mem[p2_oc14];
                    p2_acc15 <= b2_mem[p2_oc15];
                    k_y <= 2'd0;
                    k_x <= 2'd0;
                    state <= S_P2_ADDR;
                end

                S_P2_ADDR: begin
                    mac_valid <= p2_valid(p2_y, p2_x, pool_pos, k_y, k_x);
                    p1_read_addr <= p2_valid(p2_y, p2_x, pool_pos, k_y, k_x) ? p2_p1_spatial_addr(p2_y, p2_x, pool_pos, k_y, k_x) : 8'd0;
                    w2_addr0 <= p2_weight_addr(p2_oc, 4'd0, k_y, k_x);
                    w2_addr1 <= p2_weight_addr(p2_oc, 4'd1, k_y, k_x);
                    w2_addr2 <= p2_weight_addr(p2_oc, 4'd2, k_y, k_x);
                    w2_addr3 <= p2_weight_addr(p2_oc, 4'd3, k_y, k_x);
                    w2_addr4 <= p2_weight_addr(p2_oc, 4'd4, k_y, k_x);
                    w2_addr5 <= p2_weight_addr(p2_oc, 4'd5, k_y, k_x);
                    w2_addr6 <= p2_weight_addr(p2_oc, 4'd6, k_y, k_x);
                    w2_addr7 <= p2_weight_addr(p2_oc, 4'd7, k_y, k_x);
                    w2b_addr0 <= p2_weight_addr(p2_oc1, 4'd0, k_y, k_x);
                    w2b_addr1 <= p2_weight_addr(p2_oc1, 4'd1, k_y, k_x);
                    w2b_addr2 <= p2_weight_addr(p2_oc1, 4'd2, k_y, k_x);
                    w2b_addr3 <= p2_weight_addr(p2_oc1, 4'd3, k_y, k_x);
                    w2b_addr4 <= p2_weight_addr(p2_oc1, 4'd4, k_y, k_x);
                    w2b_addr5 <= p2_weight_addr(p2_oc1, 4'd5, k_y, k_x);
                    w2b_addr6 <= p2_weight_addr(p2_oc1, 4'd6, k_y, k_x);
                    w2b_addr7 <= p2_weight_addr(p2_oc1, 4'd7, k_y, k_x);
                    w2c_addr0 <= p2_weight_addr(p2_oc2, 4'd0, k_y, k_x);
                    w2c_addr1 <= p2_weight_addr(p2_oc2, 4'd1, k_y, k_x);
                    w2c_addr2 <= p2_weight_addr(p2_oc2, 4'd2, k_y, k_x);
                    w2c_addr3 <= p2_weight_addr(p2_oc2, 4'd3, k_y, k_x);
                    w2c_addr4 <= p2_weight_addr(p2_oc2, 4'd4, k_y, k_x);
                    w2c_addr5 <= p2_weight_addr(p2_oc2, 4'd5, k_y, k_x);
                    w2c_addr6 <= p2_weight_addr(p2_oc2, 4'd6, k_y, k_x);
                    w2c_addr7 <= p2_weight_addr(p2_oc2, 4'd7, k_y, k_x);
                    w2d_addr0 <= p2_weight_addr(p2_oc3, 4'd0, k_y, k_x);
                    w2d_addr1 <= p2_weight_addr(p2_oc3, 4'd1, k_y, k_x);
                    w2d_addr2 <= p2_weight_addr(p2_oc3, 4'd2, k_y, k_x);
                    w2d_addr3 <= p2_weight_addr(p2_oc3, 4'd3, k_y, k_x);
                    w2d_addr4 <= p2_weight_addr(p2_oc3, 4'd4, k_y, k_x);
                    w2d_addr5 <= p2_weight_addr(p2_oc3, 4'd5, k_y, k_x);
                    w2d_addr6 <= p2_weight_addr(p2_oc3, 4'd6, k_y, k_x);
                    w2d_addr7 <= p2_weight_addr(p2_oc3, 4'd7, k_y, k_x);
                    w2e_addr0 <= p2_weight_addr(p2_oc4, 4'd0, k_y, k_x);
                    w2e_addr1 <= p2_weight_addr(p2_oc4, 4'd1, k_y, k_x);
                    w2e_addr2 <= p2_weight_addr(p2_oc4, 4'd2, k_y, k_x);
                    w2e_addr3 <= p2_weight_addr(p2_oc4, 4'd3, k_y, k_x);
                    w2e_addr4 <= p2_weight_addr(p2_oc4, 4'd4, k_y, k_x);
                    w2e_addr5 <= p2_weight_addr(p2_oc4, 4'd5, k_y, k_x);
                    w2e_addr6 <= p2_weight_addr(p2_oc4, 4'd6, k_y, k_x);
                    w2e_addr7 <= p2_weight_addr(p2_oc4, 4'd7, k_y, k_x);
                    w2f_addr0 <= p2_weight_addr(p2_oc5, 4'd0, k_y, k_x);
                    w2f_addr1 <= p2_weight_addr(p2_oc5, 4'd1, k_y, k_x);
                    w2f_addr2 <= p2_weight_addr(p2_oc5, 4'd2, k_y, k_x);
                    w2f_addr3 <= p2_weight_addr(p2_oc5, 4'd3, k_y, k_x);
                    w2f_addr4 <= p2_weight_addr(p2_oc5, 4'd4, k_y, k_x);
                    w2f_addr5 <= p2_weight_addr(p2_oc5, 4'd5, k_y, k_x);
                    w2f_addr6 <= p2_weight_addr(p2_oc5, 4'd6, k_y, k_x);
                    w2f_addr7 <= p2_weight_addr(p2_oc5, 4'd7, k_y, k_x);
                    w2g_addr0 <= p2_weight_addr(p2_oc6, 4'd0, k_y, k_x);
                    w2g_addr1 <= p2_weight_addr(p2_oc6, 4'd1, k_y, k_x);
                    w2g_addr2 <= p2_weight_addr(p2_oc6, 4'd2, k_y, k_x);
                    w2g_addr3 <= p2_weight_addr(p2_oc6, 4'd3, k_y, k_x);
                    w2g_addr4 <= p2_weight_addr(p2_oc6, 4'd4, k_y, k_x);
                    w2g_addr5 <= p2_weight_addr(p2_oc6, 4'd5, k_y, k_x);
                    w2g_addr6 <= p2_weight_addr(p2_oc6, 4'd6, k_y, k_x);
                    w2g_addr7 <= p2_weight_addr(p2_oc6, 4'd7, k_y, k_x);
                    w2h_addr0 <= p2_weight_addr(p2_oc7, 4'd0, k_y, k_x);
                    w2h_addr1 <= p2_weight_addr(p2_oc7, 4'd1, k_y, k_x);
                    w2h_addr2 <= p2_weight_addr(p2_oc7, 4'd2, k_y, k_x);
                    w2h_addr3 <= p2_weight_addr(p2_oc7, 4'd3, k_y, k_x);
                    w2h_addr4 <= p2_weight_addr(p2_oc7, 4'd4, k_y, k_x);
                    w2h_addr5 <= p2_weight_addr(p2_oc7, 4'd5, k_y, k_x);
                    w2h_addr6 <= p2_weight_addr(p2_oc7, 4'd6, k_y, k_x);
                    w2h_addr7 <= p2_weight_addr(p2_oc7, 4'd7, k_y, k_x);
                    w2i_addr0 <= p2_weight_addr(p2_oc8, 4'd0, k_y, k_x);
                    w2i_addr1 <= p2_weight_addr(p2_oc8, 4'd1, k_y, k_x);
                    w2i_addr2 <= p2_weight_addr(p2_oc8, 4'd2, k_y, k_x);
                    w2i_addr3 <= p2_weight_addr(p2_oc8, 4'd3, k_y, k_x);
                    w2i_addr4 <= p2_weight_addr(p2_oc8, 4'd4, k_y, k_x);
                    w2i_addr5 <= p2_weight_addr(p2_oc8, 4'd5, k_y, k_x);
                    w2i_addr6 <= p2_weight_addr(p2_oc8, 4'd6, k_y, k_x);
                    w2i_addr7 <= p2_weight_addr(p2_oc8, 4'd7, k_y, k_x);
                    w2j_addr0 <= p2_weight_addr(p2_oc9, 4'd0, k_y, k_x);
                    w2j_addr1 <= p2_weight_addr(p2_oc9, 4'd1, k_y, k_x);
                    w2j_addr2 <= p2_weight_addr(p2_oc9, 4'd2, k_y, k_x);
                    w2j_addr3 <= p2_weight_addr(p2_oc9, 4'd3, k_y, k_x);
                    w2j_addr4 <= p2_weight_addr(p2_oc9, 4'd4, k_y, k_x);
                    w2j_addr5 <= p2_weight_addr(p2_oc9, 4'd5, k_y, k_x);
                    w2j_addr6 <= p2_weight_addr(p2_oc9, 4'd6, k_y, k_x);
                    w2j_addr7 <= p2_weight_addr(p2_oc9, 4'd7, k_y, k_x);
                    w2k_addr0 <= p2_weight_addr(p2_oc10, 4'd0, k_y, k_x);
                    w2k_addr1 <= p2_weight_addr(p2_oc10, 4'd1, k_y, k_x);
                    w2k_addr2 <= p2_weight_addr(p2_oc10, 4'd2, k_y, k_x);
                    w2k_addr3 <= p2_weight_addr(p2_oc10, 4'd3, k_y, k_x);
                    w2k_addr4 <= p2_weight_addr(p2_oc10, 4'd4, k_y, k_x);
                    w2k_addr5 <= p2_weight_addr(p2_oc10, 4'd5, k_y, k_x);
                    w2k_addr6 <= p2_weight_addr(p2_oc10, 4'd6, k_y, k_x);
                    w2k_addr7 <= p2_weight_addr(p2_oc10, 4'd7, k_y, k_x);
                    w2l_addr0 <= p2_weight_addr(p2_oc11, 4'd0, k_y, k_x);
                    w2l_addr1 <= p2_weight_addr(p2_oc11, 4'd1, k_y, k_x);
                    w2l_addr2 <= p2_weight_addr(p2_oc11, 4'd2, k_y, k_x);
                    w2l_addr3 <= p2_weight_addr(p2_oc11, 4'd3, k_y, k_x);
                    w2l_addr4 <= p2_weight_addr(p2_oc11, 4'd4, k_y, k_x);
                    w2l_addr5 <= p2_weight_addr(p2_oc11, 4'd5, k_y, k_x);
                    w2l_addr6 <= p2_weight_addr(p2_oc11, 4'd6, k_y, k_x);
                    w2l_addr7 <= p2_weight_addr(p2_oc11, 4'd7, k_y, k_x);
                    w2m_addr0 <= p2_weight_addr(p2_oc12, 4'd0, k_y, k_x);
                    w2m_addr1 <= p2_weight_addr(p2_oc12, 4'd1, k_y, k_x);
                    w2m_addr2 <= p2_weight_addr(p2_oc12, 4'd2, k_y, k_x);
                    w2m_addr3 <= p2_weight_addr(p2_oc12, 4'd3, k_y, k_x);
                    w2m_addr4 <= p2_weight_addr(p2_oc12, 4'd4, k_y, k_x);
                    w2m_addr5 <= p2_weight_addr(p2_oc12, 4'd5, k_y, k_x);
                    w2m_addr6 <= p2_weight_addr(p2_oc12, 4'd6, k_y, k_x);
                    w2m_addr7 <= p2_weight_addr(p2_oc12, 4'd7, k_y, k_x);
                    w2n_addr0 <= p2_weight_addr(p2_oc13, 4'd0, k_y, k_x);
                    w2n_addr1 <= p2_weight_addr(p2_oc13, 4'd1, k_y, k_x);
                    w2n_addr2 <= p2_weight_addr(p2_oc13, 4'd2, k_y, k_x);
                    w2n_addr3 <= p2_weight_addr(p2_oc13, 4'd3, k_y, k_x);
                    w2n_addr4 <= p2_weight_addr(p2_oc13, 4'd4, k_y, k_x);
                    w2n_addr5 <= p2_weight_addr(p2_oc13, 4'd5, k_y, k_x);
                    w2n_addr6 <= p2_weight_addr(p2_oc13, 4'd6, k_y, k_x);
                    w2n_addr7 <= p2_weight_addr(p2_oc13, 4'd7, k_y, k_x);
                    w2o_addr0 <= p2_weight_addr(p2_oc14, 4'd0, k_y, k_x);
                    w2o_addr1 <= p2_weight_addr(p2_oc14, 4'd1, k_y, k_x);
                    w2o_addr2 <= p2_weight_addr(p2_oc14, 4'd2, k_y, k_x);
                    w2o_addr3 <= p2_weight_addr(p2_oc14, 4'd3, k_y, k_x);
                    w2o_addr4 <= p2_weight_addr(p2_oc14, 4'd4, k_y, k_x);
                    w2o_addr5 <= p2_weight_addr(p2_oc14, 4'd5, k_y, k_x);
                    w2o_addr6 <= p2_weight_addr(p2_oc14, 4'd6, k_y, k_x);
                    w2o_addr7 <= p2_weight_addr(p2_oc14, 4'd7, k_y, k_x);
                    w2p_addr0 <= p2_weight_addr(p2_oc15, 4'd0, k_y, k_x);
                    w2p_addr1 <= p2_weight_addr(p2_oc15, 4'd1, k_y, k_x);
                    w2p_addr2 <= p2_weight_addr(p2_oc15, 4'd2, k_y, k_x);
                    w2p_addr3 <= p2_weight_addr(p2_oc15, 4'd3, k_y, k_x);
                    w2p_addr4 <= p2_weight_addr(p2_oc15, 4'd4, k_y, k_x);
                    w2p_addr5 <= p2_weight_addr(p2_oc15, 4'd5, k_y, k_x);
                    w2p_addr6 <= p2_weight_addr(p2_oc15, 4'd6, k_y, k_x);
                    w2p_addr7 <= p2_weight_addr(p2_oc15, 4'd7, k_y, k_x);
                    state <= S_P2_READ;
                end

                S_P2_READ: begin
                    state <= S_P2_MUL;
                end

                S_P2_MUL: begin
                    state <= S_P2_REDUCE0;
                end

                S_P2_REDUCE0: begin
                    state <= S_P2_REDUCE1;
                end

                S_P2_REDUCE1: begin
                    state <= S_P2_ACC;
                end

                S_P2_ACC: begin
                    acc <= acc + conv2_partial_sum;
                    p2_acc1 <= p2_acc1 + conv2_partial_sum1;
                    p2_acc2 <= p2_acc2 + conv2_partial_sum2;
                    p2_acc3 <= p2_acc3 + conv2_partial_sum3;
                    p2_acc4 <= p2_acc4 + conv2_partial_sum4;
                    p2_acc5 <= p2_acc5 + conv2_partial_sum5;
                    p2_acc6 <= p2_acc6 + conv2_partial_sum6;
                    p2_acc7 <= p2_acc7 + conv2_partial_sum7;
                    p2_acc8 <= p2_acc8 + conv2_partial_sum8;
                    p2_acc9 <= p2_acc9 + conv2_partial_sum9;
                    p2_acc10 <= p2_acc10 + conv2_partial_sum10;
                    p2_acc11 <= p2_acc11 + conv2_partial_sum11;
                    p2_acc12 <= p2_acc12 + conv2_partial_sum12;
                    p2_acc13 <= p2_acc13 + conv2_partial_sum13;
                    p2_acc14 <= p2_acc14 + conv2_partial_sum14;
                    p2_acc15 <= p2_acc15 + conv2_partial_sum15;
                    if (k_y == 2'd2 && k_x == 2'd2) begin
                        mac_valid <= 1'b0;
                        state <= S_P2_POOL;
                    end else begin
                        if (k_x == 2'd2) begin
                            k_x <= 2'd0;
                            k_y <= k_y + 2'd1;
                        end else begin
                            k_x <= k_x + 2'd1;
                        end
                        state <= S_P2_ADDR;
                    end
                end

                S_P2_POOL: begin
                    if (p2_act > pool_max) begin
                        pool_max <= p2_act;
                    end
                    if (p2_act1 > p2_pool_max1) begin
                        p2_pool_max1 <= p2_act1;
                    end
                    if (p2_act2 > p2_pool_max2) begin
                        p2_pool_max2 <= p2_act2;
                    end
                    if (p2_act3 > p2_pool_max3) begin
                        p2_pool_max3 <= p2_act3;
                    end
                    if (p2_act4 > p2_pool_max4) begin
                        p2_pool_max4 <= p2_act4;
                    end
                    if (p2_act5 > p2_pool_max5) begin
                        p2_pool_max5 <= p2_act5;
                    end
                    if (p2_act6 > p2_pool_max6) begin
                        p2_pool_max6 <= p2_act6;
                    end
                    if (p2_act7 > p2_pool_max7) begin
                        p2_pool_max7 <= p2_act7;
                    end
                    if (p2_act8 > p2_pool_max8) begin
                        p2_pool_max8 <= p2_act8;
                    end
                    if (p2_act9 > p2_pool_max9) begin
                        p2_pool_max9 <= p2_act9;
                    end
                    if (p2_act10 > p2_pool_max10) begin
                        p2_pool_max10 <= p2_act10;
                    end
                    if (p2_act11 > p2_pool_max11) begin
                        p2_pool_max11 <= p2_act11;
                    end
                    if (p2_act12 > p2_pool_max12) begin
                        p2_pool_max12 <= p2_act12;
                    end
                    if (p2_act13 > p2_pool_max13) begin
                        p2_pool_max13 <= p2_act13;
                    end
                    if (p2_act14 > p2_pool_max14) begin
                        p2_pool_max14 <= p2_act14;
                    end
                    if (p2_act15 > p2_pool_max15) begin
                        p2_pool_max15 <= p2_act15;
                    end

                    if (pool_pos == 2'd3) begin
                        state <= S_P2_STORE;
                    end else begin
                        pool_pos <= pool_pos + 2'd1;
                        state <= S_P2_CONV_INIT;
                    end
                end

                S_P2_STORE: begin
                    p2_mem[p2_store_addr] <= pool_max;
                    state <= S_P2_STORE1;
                end

                S_P2_STORE1: begin
                    p2_mem[p2_store_addr1] <= p2_pool_max1;
                    state <= S_P2_STORE2;
                end

                S_P2_STORE2: begin
                    p2_mem[p2_store_addr2] <= p2_pool_max2;
                    state <= S_P2_STORE3;
                end

                S_P2_STORE3: begin
                    p2_mem[p2_store_addr3] <= p2_pool_max3;
                    state <= S_P2_STORE4;
                end

                S_P2_STORE4: begin
                    p2_mem[p2_store_addr4] <= p2_pool_max4;
                    state <= S_P2_STORE5;
                end

                S_P2_STORE5: begin
                    p2_mem[p2_store_addr5] <= p2_pool_max5;
                    state <= S_P2_STORE6;
                end

                S_P2_STORE6: begin
                    p2_mem[p2_store_addr6] <= p2_pool_max6;
                    state <= S_P2_STORE7;
                end

                S_P2_STORE7: begin
                    p2_mem[p2_store_addr7] <= p2_pool_max7;
                    state <= S_P2_STORE8;
                end

                S_P2_STORE8: begin
                    p2_mem[p2_store_addr8] <= p2_pool_max8;
                    state <= S_P2_STORE9;
                end

                S_P2_STORE9: begin
                    p2_mem[p2_store_addr9] <= p2_pool_max9;
                    state <= S_P2_STORE10;
                end

                S_P2_STORE10: begin
                    p2_mem[p2_store_addr10] <= p2_pool_max10;
                    state <= S_P2_STORE11;
                end

                S_P2_STORE11: begin
                    p2_mem[p2_store_addr11] <= p2_pool_max11;
                    state <= S_P2_STORE12;
                end

                S_P2_STORE12: begin
                    p2_mem[p2_store_addr12] <= p2_pool_max12;
                    state <= S_P2_STORE13;
                end

                S_P2_STORE13: begin
                    p2_mem[p2_store_addr13] <= p2_pool_max13;
                    state <= S_P2_STORE14;
                end

                S_P2_STORE14: begin
                    p2_mem[p2_store_addr14] <= p2_pool_max14;
                    state <= S_P2_STORE15;
                end

                S_P2_STORE15: begin
                    p2_mem[p2_store_addr15] <= p2_pool_max15;
                    p2_oc <= 4'd0;
                    if (p2_x == 3'd6) begin
                        p2_x <= 3'd0;
                        if (p2_y == 3'd6) begin
                            state <= S_FC_INIT;
                        end else begin
                            p2_y <= p2_y + 3'd1;
                            state <= S_P2_INIT;
                        end
                    end else begin
                        p2_x <= p2_x + 3'd1;
                        state <= S_P2_INIT;
                    end
                end

                S_FC_INIT: begin
                    fc_i <= 10'd0;
                    mac_valid <= 1'b0;
                    state <= S_FC_ADDR;
                end

                S_FC_ADDR: begin
                    p2_read_addr <= fc_i;
                    wfc_addr <= fc_weight_addr(4'd0, fc_i);
                    wfc_addr1 <= fc_weight_addr(4'd1, fc_i);
                    wfc_addr2 <= fc_weight_addr(4'd2, fc_i);
                    wfc_addr3 <= fc_weight_addr(4'd3, fc_i);
                    wfc_addr4 <= fc_weight_addr(4'd4, fc_i);
                    wfc_addr5 <= fc_weight_addr(4'd5, fc_i);
                    wfc_addr6 <= fc_weight_addr(4'd6, fc_i);
                    wfc_addr7 <= fc_weight_addr(4'd7, fc_i);
                    wfc_addr8 <= fc_weight_addr(4'd8, fc_i);
                    wfc_addr9 <= fc_weight_addr(4'd9, fc_i);
                    state <= S_FC_MUL;
                end

                S_FC_MUL: begin
                    state <= S_FC_ACC;
                end

                S_FC_ACC: begin
                    if (fc_i == 10'd783) begin
                        state <= S_FC_PAIR_REDUCE;
                    end else begin
                        fc_i <= fc_i + 10'd1;
                        state <= S_FC_ADDR;
                    end
                end

                S_FC_PAIR_REDUCE: begin
                    if (fc_acc1 > fc_acc0) begin
                        fc_pair01_logit <= fc_acc1;
                        fc_pair01_digit <= 4'd1;
                    end else begin
                        fc_pair01_logit <= fc_acc0;
                        fc_pair01_digit <= 4'd0;
                    end

                    if (fc_acc3 > fc_acc2) begin
                        fc_pair23_logit <= fc_acc3;
                        fc_pair23_digit <= 4'd3;
                    end else begin
                        fc_pair23_logit <= fc_acc2;
                        fc_pair23_digit <= 4'd2;
                    end

                    if (fc_acc5 > fc_acc4) begin
                        fc_pair45_logit <= fc_acc5;
                        fc_pair45_digit <= 4'd5;
                    end else begin
                        fc_pair45_logit <= fc_acc4;
                        fc_pair45_digit <= 4'd4;
                    end

                    if (fc_acc7 > fc_acc6) begin
                        fc_pair67_logit <= fc_acc7;
                        fc_pair67_digit <= 4'd7;
                    end else begin
                        fc_pair67_logit <= fc_acc6;
                        fc_pair67_digit <= 4'd6;
                    end

                    if (fc_acc9 > fc_acc8) begin
                        fc_pair89_logit <= fc_acc9;
                        fc_pair89_digit <= 4'd9;
                    end else begin
                        fc_pair89_logit <= fc_acc8;
                        fc_pair89_digit <= 4'd8;
                    end

                    state <= S_FC_GROUP_REDUCE;
                end

                S_FC_GROUP_REDUCE: begin
                    if (fc_pair23_logit > fc_pair01_logit) begin
                        fc_group03_logit <= fc_pair23_logit;
                        fc_group03_digit <= fc_pair23_digit;
                    end else begin
                        fc_group03_logit <= fc_pair01_logit;
                        fc_group03_digit <= fc_pair01_digit;
                    end

                    if (fc_pair67_logit > fc_pair45_logit) begin
                        fc_group47_logit <= fc_pair67_logit;
                        fc_group47_digit <= fc_pair67_digit;
                    end else begin
                        fc_group47_logit <= fc_pair45_logit;
                        fc_group47_digit <= fc_pair45_digit;
                    end

                    state <= S_FC_CLASS_DONE;
                end

                S_FC_CLASS_DONE: begin
                    if ((fc_group47_logit > fc_group03_logit) && (fc_group47_logit > fc_pair89_logit)) begin
                        predicted_digit <= fc_group47_digit;
                    end else if (fc_pair89_logit > fc_group03_logit) begin
                        predicted_digit <= fc_pair89_digit;
                    end else begin
                        predicted_digit <= fc_group03_digit;
                    end
                    done <= 1'b1;
                    busy <= 1'b0;
                    state <= S_DONE;
                end

                S_DONE: begin
                    done <= 1'b1;
                    busy <= 1'b0;
                    if (!start) begin
                        state <= S_IDLE;
                    end
                end

                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

endmodule
