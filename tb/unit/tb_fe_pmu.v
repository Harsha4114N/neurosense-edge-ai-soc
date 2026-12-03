`timescale 1ns / 1ps

module tb_fe_pmu;
    reg         clk = 0;
    reg         rst_n = 0;
    reg         soc_enable = 0;
    reg         irq_clear = 0;
    reg         sample_valid = 0;
    reg  [11:0] sample_in = 0;
    reg  [23:0] energy_thresh = 24'd5000;
    reg         infer_done = 0;
    reg  [3:0]  pred_class = 0;

    wire         frame_done, wake_req, core_clk_en, start_infer, host_irq, core_clk;
    wire [23:0]  last_energy;
    wire [127:0] feat_flat;
    wire [1:0]   pmu_state;
    wire [31:0]  total_cycles, active_cycles;

    reg [11:0] adc_mem [0:255];
    integer f, i;

    always #5 clk = ~clk;

    sensor_activity_fe u_fe (
        .clk(clk), .rst_n(rst_n), .enable(soc_enable),
        .sample_valid(sample_valid), .sample_in(sample_in),
        .energy_thresh(energy_thresh), .frame_done(frame_done),
        .wake_req(wake_req), .last_energy(last_energy), .feat_flat(feat_flat)
    );

    neurosense_pmu u_pmu (
        .clk(clk), .rst_n(rst_n), .soc_enable(soc_enable),
        .irq_clear(irq_clear), .force_wake(1'b0),
        .sample_valid(sample_valid), .frame_done(frame_done),
        .wake_req(wake_req), .infer_done(infer_done), .pred_class(pred_class),
        .core_clk_en(core_clk_en), .start_infer(start_infer),
        .host_irq(host_irq), .pmu_state(pmu_state),
        .total_cycles(total_cycles), .active_cycles(active_cycles)
    );

    icg_cell u_icg (.clk(clk), .en(core_clk_en), .scan_en(1'b0), .gclk(core_clk));

    initial begin
        $dumpfile("tb_fe_pmu.vcd");
        $dumpvars(0, tb_fe_pmu);
        $readmemh("fw/golden_model/sensor_stream.hex", adc_mem);

        #20 rst_n = 1; soc_enable = 1;

        for (f = 0; f < 4; f = f + 1) begin
            for (i = 0; i < 32; i = i + 1) begin
                @(posedge clk);
                sample_valid <= 1'b1;
                sample_in    <= adc_mem[f*32 + i];
            end
            @(posedge clk);
            sample_valid <= 1'b0;
            #20;
            $display("Frame %0d | Energy=%0d | Wake=%b | CoreClkEn=%b | PMU=%0d",
                     f, last_energy, wake_req, core_clk_en, pmu_state);

            if (core_clk_en) begin
                repeat(10) @(posedge clk);
                infer_done <= 1'b1;
                pred_class <= f[3:0];
                @(posedge clk);
                infer_done <= 1'b0;
                #20;
                $display("  -> Inference Done: Pred=%0d | HostIRQ=%b | ActiveCycles=%0d/%0d",
                         pred_class, host_irq, active_cycles, total_cycles);
                if (host_irq) begin
                    @(posedge clk); irq_clear <= 1'b1;
                    @(posedge clk); irq_clear <= 1'b0;
                end
            end
            #30;
        end
        $finish;
    end
endmodule
