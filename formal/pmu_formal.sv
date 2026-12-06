module pmu_formal (
    input wire clk, input wire rst_n, input wire soc_enable,
    input wire irq_clear, input wire force_wake, input wire sample_valid,
    input wire frame_done, input wire wake_req, input wire infer_done,
    input wire [3:0] pred_class
);
    wire core_clk_en, start_infer, host_irq;
    wire [1:0] pmu_state;
    wire [31:0] total_cycles, active_cycles;

    neurosense_pmu dut (.*);

    reg f_past_valid = 0;
    always @(posedge clk) f_past_valid <= 1'b1;
    always @(*) if (!f_past_valid) assume (!rst_n);

    always @(posedge clk) if (f_past_valid && rst_n && $past(rst_n)) begin
        // 1. Core clock enable is asserted strictly in ST_INFER_ACTIVE
        assert (core_clk_en == (pmu_state == 2'd2));
        // 2. Host IRQ is asserted strictly in ST_HOST_IRQ
        assert (host_irq == (pmu_state == 2'd3));
        // 3. Never wakes from DEEP_SLEEP to INFER_ACTIVE without force_wake
        if ($past(pmu_state) == 2'd0 && pmu_state == 2'd2)
            assert ($past(soc_enable && force_wake));
        // 4. Never transitions from SENSE_CAPTURE to INFER_ACTIVE without wake_req or force_wake
        if ($past(pmu_state) == 2'd1 && pmu_state == 2'd2)
            assert ($past(soc_enable && (force_wake || (frame_done && wake_req))));
        // 5. Noise class 0 never triggers a host interrupt
        if ($past(pmu_state) == 2'd2 && $past(soc_enable && infer_done && pred_class == 4'd0))
            assert (!host_irq && pmu_state == 2'd0);

        cover (pmu_state == 2'd0);
        cover (pmu_state == 2'd1);
        cover (pmu_state == 2'd2);
        cover (pmu_state == 2'd3);
    end
endmodule
