`timescale 1ns / 1ps

module neurosense_pmu (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        soc_enable,
    input  wire        irq_clear,
    input  wire        force_wake,
    input  wire        sample_valid,
    input  wire        frame_done,
    input  wire        wake_req,
    input  wire        infer_done,
    input  wire [3:0]  pred_class,
    output reg         core_clk_en,
    output reg         start_infer,
    output reg         host_irq,
    output reg  [1:0]  pmu_state,
    output reg  [31:0] total_cycles,
    output reg  [31:0] active_cycles
);

    localparam [1:0] ST_DEEP_SLEEP    = 2'd0,
                     ST_SENSE_CAPTURE = 2'd1,
                     ST_INFER_ACTIVE  = 2'd2,
                     ST_HOST_IRQ      = 2'd3;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pmu_state     <= ST_DEEP_SLEEP;
            core_clk_en   <= 1'b0;
            start_infer   <= 1'b0;
            host_irq      <= 1'b0;
            total_cycles  <= 32'd0;
            active_cycles <= 32'd0;
        end else begin
            start_infer <= 1'b0;

            if (!soc_enable) begin
                pmu_state     <= ST_DEEP_SLEEP;
                core_clk_en   <= 1'b0;
                host_irq      <= 1'b0;
                total_cycles  <= 32'd0;
                active_cycles <= 32'd0;
            end else begin
                total_cycles <= total_cycles + 32'd1;
                if (core_clk_en)
                    active_cycles <= active_cycles + 32'd1;

                case (pmu_state)
                    ST_DEEP_SLEEP: begin
                        core_clk_en <= 1'b0;
                        if (force_wake) begin
                            pmu_state   <= ST_INFER_ACTIVE;
                            core_clk_en <= 1'b1;
                            start_infer <= 1'b1;
                        end else if (sample_valid) begin
                            pmu_state <= ST_SENSE_CAPTURE;
                        end
                    end

                    ST_SENSE_CAPTURE: begin
                        core_clk_en <= 1'b0;
                        if (force_wake || (frame_done && wake_req)) begin
                            pmu_state   <= ST_INFER_ACTIVE;
                            core_clk_en <= 1'b1;
                            start_infer <= 1'b1;
                        end else if (frame_done && !wake_req) begin
                            pmu_state <= ST_DEEP_SLEEP;
                        end
                    end

                    ST_INFER_ACTIVE: begin
                        core_clk_en <= 1'b1;
                        if (infer_done) begin
                            core_clk_en <= 1'b0;
                            if (pred_class != 4'd0) begin
                                pmu_state <= ST_HOST_IRQ;
                                host_irq  <= 1'b1;
                            end else begin
                                pmu_state <= ST_DEEP_SLEEP;
                            end
                        end
                    end

                    ST_HOST_IRQ: begin
                        core_clk_en <= 1'b0;
                        if (irq_clear) begin
                            host_irq  <= 1'b0;
                            pmu_state <= ST_DEEP_SLEEP;
                        end
                    end
                endcase
            end
        end
    end

endmodule
