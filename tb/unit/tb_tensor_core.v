`timescale 1ns / 1ps

module tb_tensor_core;
    reg clk = 0, rst_n = 0, start = 0, sample_valid = 0;
    reg [11:0] sample_in = 0;
    wire frame_done, wake_req, done;
    wire [23:0] last_energy;
    wire [127:0] feat_flat;
    wire [3:0] pred_class;
    wire [15:0] conf_score;
    wire [31:0] skipped_macs, executed_macs;
    reg [31:0] prev_skip, prev_exec;

    reg [11:0] adc_mem [0:255];
    integer f, i;
    always #5 clk = ~clk;

    sensor_activity_fe u_fe (
        .clk(clk), .rst_n(rst_n), .enable(1'b1),
        .sample_valid(sample_valid), .sample_in(sample_in),
        .energy_thresh(24'd5000), .frame_done(frame_done),
        .wake_req(wake_req), .last_energy(last_energy), .feat_flat(feat_flat)
    );

    sparse_tensor_core u_core (
        .clk(clk), .clk_en(1'b1), .rst_n(rst_n), .start(start), .feat_flat(feat_flat),
        .mem_we(1'b0), .mem_bank(2'd0), .mem_addr(8'd0), .mem_wdata(12'd0),
        .done(done), .pred_class(pred_class), .conf_score(conf_score),
        .skipped_macs(skipped_macs), .executed_macs(executed_macs)
    );

    initial begin
        $readmemh("fw/golden_model/sensor_stream.hex", adc_mem);
        #20 rst_n = 1;
        $display("Frame | Energy | PredCls | Score | ExecMACs | SkipMACs");
        for (f = 0; f < 8; f = f + 1) begin
            for (i = 0; i < 32; i = i + 1) begin
                @(posedge clk); sample_valid <= 1'b1; sample_in <= adc_mem[f*32 + i];
            end
            @(posedge clk); sample_valid <= 1'b0;
            prev_skip = skipped_macs; prev_exec = executed_macs;
            @(posedge clk); start <= 1'b1;
            @(posedge clk); start <= 1'b0;
            wait(done);
            $display("  %0d   | %6d |    %0d    | %5d |   %3d    |   %3d",
                     f, last_energy, pred_class, $signed(conf_score),
                     executed_macs - prev_exec, skipped_macs - prev_skip);
            #20;
        end
        $finish;
    end
endmodule
