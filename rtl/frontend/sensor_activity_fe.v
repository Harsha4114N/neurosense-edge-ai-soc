`timescale 1ns / 1ps

module sensor_activity_fe (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         enable,
    input  wire         sample_valid,
    input  wire [11:0]  sample_in,
    input  wire [23:0]  energy_thresh,
    output reg          frame_done,
    output reg          wake_req,
    output reg  [23:0]  last_energy,
    output wire [127:0] feat_flat
);

    reg [4:0]  sample_cnt;
    reg [23:0] energy_acc;
    reg [11:0] prev_sample;
    reg [7:0]  feat_mem [0:15];

    wire [12:0] s_ext    = {sample_in[11], sample_in};
    wire [12:0] abs_s    = s_ext[12] ? (~s_ext + 13'd1) : s_ext;
    wire [23:0] next_eng = energy_acc + {11'd0, abs_s};

    wire [12:0] p_ext    = {prev_sample[11], prev_sample};
    wire [12:0] pair_sum = p_ext + s_ext;
    /* verilator lint_off UNUSEDSIGNAL */ wire [12:0] abs_pair = pair_sum[12] ? (~pair_sum + 13'd1) : pair_sum;
    wire [7:0]  feat_val = abs_pair[12] ? 8'd127 : {1'b0, abs_pair[11:5]};

    genvar g;
    generate
        for (g = 0; g < 16; g = g + 1) begin : gen_feat_pack
            assign feat_flat[g*8 +: 8] = feat_mem[g];
        end
    endgenerate

    integer idx;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_cnt  <= 5'd0;
            energy_acc  <= 24'd0;
            prev_sample <= 12'd0;
            frame_done  <= 1'b0;
            wake_req    <= 1'b0;
            last_energy <= 24'd0;
            for (idx = 0; idx < 16; idx = idx + 1)
                feat_mem[idx] <= 8'd0;
        end else begin
            frame_done <= 1'b0;
            wake_req   <= 1'b0;

            if (!enable) begin
                sample_cnt <= 5'd0;
                energy_acc <= 24'd0;
            end else if (sample_valid) begin
                if (!sample_cnt[0]) begin
                    prev_sample <= sample_in;
                end else begin
                    feat_mem[sample_cnt[4:1]] <= feat_val;
                end

                if (sample_cnt == 5'd31) begin
                    sample_cnt  <= 5'd0;
                    energy_acc  <= 24'd0;
                    last_energy <= next_eng;
                    frame_done  <= 1'b1;
                    wake_req    <= (next_eng >= energy_thresh);
                end else begin
                    sample_cnt <= sample_cnt + 5'd1;
                    energy_acc <= next_eng;
                end
            end
        end
    end

endmodule
