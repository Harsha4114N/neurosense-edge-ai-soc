`timescale 1ns / 1ps

module sparse_tensor_core (
    input  wire         clk,
    input  wire         clk_en,
    input  wire         rst_n,
    input  wire         start,
    input  wire [127:0] feat_flat,
    input  wire         mem_we,
    input  wire [1:0]   mem_bank,
    input  wire [7:0]   mem_addr,
    input  wire [11:0]  mem_wdata,
    output reg          done,
    output reg  [3:0]   pred_class,
    output reg  [15:0]  conf_score,
    output reg  [31:0]  skipped_macs,
    output reg  [31:0]  executed_macs
);

    reg [11:0] w1_mem [0:255];
    reg [7:0]  b1_mem [0:15];
    reg [11:0] w2_mem [0:63];
    reg [7:0]  b2_mem [0:3];
    reg [7:0]  hid_mem [0:15];

`ifndef SYNTHESIS
    initial begin
        $readmemh("fw/golden_model/weights_l1.hex", w1_mem);
        $readmemh("fw/golden_model/bias_l1.hex",    b1_mem);
        $readmemh("fw/golden_model/weights_l2.hex", w2_mem);
        $readmemh("fw/golden_model/bias_l2.hex",    b2_mem);
    end
`endif

    always @(posedge clk) begin
        if (mem_we) begin
            case (mem_bank)
                2'd0: w1_mem[mem_addr]      <= mem_wdata;
                2'd1: b1_mem[mem_addr[3:0]] <= mem_wdata[7:0];
                2'd2: w2_mem[mem_addr[5:0]] <= mem_wdata;
                2'd3: b2_mem[mem_addr[1:0]] <= mem_wdata[7:0];
            endcase
        end
    end

    localparam [1:0] S_IDLE = 2'd0, S_L1 = 2'd1, S_L2 = 2'd2, S_DONE = 2'd3;
    reg [1:0] state;
    reg [3:0] neuron_idx, slot_idx, in_idx;
    /* verilator lint_off UNUSEDSIGNAL */
    reg signed [23:0] acc;
    /* verilator lint_on UNUSEDSIGNAL */
    reg signed [15:0] best_score;

    wire [11:0] rle_word   = (state == S_L1) ? w1_mem[{neuron_idx, slot_idx}]
                                             : w2_mem[{neuron_idx[1:0], slot_idx}];
    wire [3:0]  skip_zeros = rle_word[11:8];
    wire signed [7:0] w_val = rle_word[7:0];
    wire [4:0]  target_idx = {1'b0, in_idx} + {1'b0, skip_zeros};
    wire [4:0]  next_in    = target_idx + 5'd1;

    wire signed [7:0] act_raw = (state == S_L1) ? feat_flat[{target_idx[3:0], 3'b000} +: 8]
                                                : hid_mem[target_idx[3:0]];
    wire        zero_skip_dyn = (w_val == 8'sd0) || (act_raw == 8'sd0);

    wire signed [7:0]  op_w   = zero_skip_dyn ? 8'sd0 : w_val;
    wire signed [7:0]  op_a   = zero_skip_dyn ? 8'sd0 : act_raw;
    wire signed [15:0] prod   = op_w * op_a;
    wire signed [23:0] acc_next = acc + {{8{prod[15]}}, prod};

    wire [17:0] relu_sh = acc_next[23] ? 18'd0 : acc_next[23:6];
    wire [7:0]  relu_q  = (|relu_sh[17:7]) ? 8'd127 : {1'b0, relu_sh[6:0]};
    wire signed [15:0] logit_q = acc_next[21:6];

    wire [7:0] b1_init = b1_mem[0];
    wire [7:0] b2_init = b2_mem[0];
    wire [7:0] b1_nxt  = b1_mem[neuron_idx + 4'd1];
    wire [7:0] b2_nxt  = b2_mem[neuron_idx[1:0] + 2'd1];
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; done <= 1'b0; pred_class <= 4'd0;
            conf_score <= 16'd0; skipped_macs <= 32'd0; executed_macs <= 32'd0;
            neuron_idx <= 4'd0; slot_idx <= 4'd0; in_idx <= 4'd0;
            acc <= 24'sd0; best_score <= -16'sd32768;
        end else begin
            done <= 1'b0;
            if (clk_en) begin
                case (state)
                    S_IDLE: if (start) begin
                        state <= S_L1; neuron_idx <= 4'd0; slot_idx <= 4'd0; in_idx <= 4'd0;
                        acc <= {{10{b1_init[7]}}, b1_init, 6'b0};
                    end
                    S_L1: begin
                        if (target_idx >= 5'd16) begin
                            skipped_macs <= skipped_macs + {27'd0, (5'd16 - {1'b0, in_idx})};
                            hid_mem[neuron_idx] <= (acc[23] ? 8'd0 : ((|acc[23:13]) ? 8'd127 : {1'b0, acc[12:6]}));
                            slot_idx <= 4'd0; in_idx <= 4'd0;
                            if (neuron_idx == 4'd15) begin
                                state <= S_L2; neuron_idx <= 4'd0;
                                acc <= {{10{b2_init[7]}}, b2_init, 6'b0};
                            end else begin
                                neuron_idx <= neuron_idx + 4'd1;
                                acc <= {{10{b1_nxt[7]}}, b1_nxt, 6'b0};
                            end
                        end else begin
                            skipped_macs  <= skipped_macs  + {28'd0, skip_zeros} + {31'd0, zero_skip_dyn};
                            executed_macs <= executed_macs + {31'd0, ~zero_skip_dyn};
                            if (next_in == 5'd16 || slot_idx == 4'd15) begin
                                hid_mem[neuron_idx] <= relu_q;
                                slot_idx <= 4'd0; in_idx <= 4'd0;
                                if (neuron_idx == 4'd15) begin
                                    state <= S_L2; neuron_idx <= 4'd0;
                                    acc <= {{10{b2_init[7]}}, b2_init, 6'b0};
                                end else begin
                                    neuron_idx <= neuron_idx + 4'd1;
                                    acc <= {{10{b1_nxt[7]}}, b1_nxt, 6'b0};
                                end
                            end else begin
                                acc <= acc_next; in_idx <= next_in[3:0]; slot_idx <= slot_idx + 4'd1;
                            end
                        end
                    end
                    S_L2: begin
                        if (target_idx >= 5'd16) begin
                            skipped_macs <= skipped_macs + {27'd0, (5'd16 - {1'b0, in_idx})};
                            if (neuron_idx == 4'd0 || $signed(acc[21:6]) > $signed(best_score)) begin
                                best_score <= acc[21:6]; pred_class <= neuron_idx;
                            end
                            slot_idx <= 4'd0; in_idx <= 4'd0;
                            if (neuron_idx == 4'd3) state <= S_DONE;
                            else begin
                                neuron_idx <= neuron_idx + 4'd1;
                                acc <= {{10{b2_nxt[7]}}, b2_nxt, 6'b0};
                            end
                        end else begin
                            skipped_macs  <= skipped_macs  + {28'd0, skip_zeros} + {31'd0, zero_skip_dyn};
                            executed_macs <= executed_macs + {31'd0, ~zero_skip_dyn};
                            if (next_in == 5'd16 || slot_idx == 4'd15) begin
                                if (neuron_idx == 4'd0 || $signed(logit_q) > $signed(best_score)) begin
                                    best_score <= logit_q; pred_class <= neuron_idx;
                                end
                                slot_idx <= 4'd0; in_idx <= 4'd0;
                                if (neuron_idx == 4'd3) state <= S_DONE;
                                else begin
                                    neuron_idx <= neuron_idx + 4'd1;
                                    acc <= {{10{b2_nxt[7]}}, b2_nxt, 6'b0};
                                end
                            end else begin
                                acc <= acc_next; in_idx <= next_in[3:0]; slot_idx <= slot_idx + 4'd1;
                            end
                        end
                    end
                    S_DONE: begin
                        conf_score <= best_score; done <= 1'b1; state <= S_IDLE;
                    end
                endcase
            end
        end
    end
endmodule
