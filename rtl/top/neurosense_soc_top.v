`timescale 1ns / 1ps

module neurosense_soc_top (
    input  wire        clk,
    input  wire        rst_n,
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire        scan_en,
    /* verilator lint_on UNUSEDSIGNAL */
    input  wire        adc_valid,
    input  wire [11:0] adc_data,
    output wire        host_irq,
    output wire [1:0]  pmu_state_out,
    input  wire [31:0] s_axi_awaddr,
    input  wire [2:0]  s_axi_awprot,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,
    output wire [1:0]  s_axi_bresp,
    output wire        s_axi_bvalid,
    input  wire        s_axi_bready,
    input  wire [31:0] s_axi_araddr,
    input  wire [2:0]  s_axi_arprot,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,
    output wire [31:0] s_axi_rdata,
    output wire [1:0]  s_axi_rresp,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready
);

    wire        soc_enable, soft_reset, irq_clear, force_wake;
    wire [23:0] energy_thresh;
    wire        mem_we;
    wire [1:0]  mem_bank;
    wire [7:0]  mem_addr;
    wire [11:0] mem_wdata;

    wire        frame_done, wake_req;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [23:0] last_energy;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [127:0] feat_flat;

    wire        core_clk_en, start_infer, infer_done;
    wire [3:0]  pred_class;
    wire [15:0] conf_score;
    wire [31:0] total_cycles, active_cycles, skipped_macs, executed_macs;
    wire        effective_en = soc_enable & ~soft_reset;

    axi4_lite_slave u_axi (
        .aclk(clk), .aresetn(rst_n),
        .s_axi_awaddr(s_axi_awaddr), .s_axi_awprot(s_axi_awprot),
        .s_axi_awvalid(s_axi_awvalid), .s_axi_awready(s_axi_awready),
        .s_axi_wdata(s_axi_wdata), .s_axi_wstrb(s_axi_wstrb),
        .s_axi_wvalid(s_axi_wvalid), .s_axi_wready(s_axi_wready),
        .s_axi_bresp(s_axi_bresp), .s_axi_bvalid(s_axi_bvalid), .s_axi_bready(s_axi_bready),
        .s_axi_araddr(s_axi_araddr), .s_axi_arprot(s_axi_arprot),
        .s_axi_arvalid(s_axi_arvalid), .s_axi_arready(s_axi_arready),
        .s_axi_rdata(s_axi_rdata), .s_axi_rresp(s_axi_rresp),
        .s_axi_rvalid(s_axi_rvalid), .s_axi_rready(s_axi_rready),
        .soc_enable(soc_enable), .soft_reset(soft_reset),
        .irq_clear(irq_clear), .force_wake(force_wake),
        .energy_thresh(energy_thresh), .mem_we(mem_we),
        .mem_bank(mem_bank), .mem_addr(mem_addr), .mem_wdata(mem_wdata),
        .pmu_state(pmu_state_out), .host_irq(host_irq),
        .pred_class(pred_class), .conf_score(conf_score),
        .total_cycles(total_cycles), .active_cycles(active_cycles),
        .skipped_macs(skipped_macs), .executed_macs(executed_macs)
    );

    sensor_activity_fe u_fe (
        .clk(clk), .rst_n(rst_n), .enable(effective_en),
        .sample_valid(adc_valid), .sample_in(adc_data),
        .energy_thresh(energy_thresh), .frame_done(frame_done),
        .wake_req(wake_req), .last_energy(last_energy), .feat_flat(feat_flat)
    );

    neurosense_pmu u_pmu (
        .clk(clk), .rst_n(rst_n), .soc_enable(effective_en),
        .irq_clear(irq_clear), .force_wake(force_wake),
        .sample_valid(adc_valid), .frame_done(frame_done),
        .wake_req(wake_req), .infer_done(infer_done), .pred_class(pred_class),
        .core_clk_en(core_clk_en), .start_infer(start_infer),
        .host_irq(host_irq), .pmu_state(pmu_state_out),
        .total_cycles(total_cycles), .active_cycles(active_cycles)
    );

    sparse_tensor_core u_core (
        .clk(clk), .clk_en(core_clk_en | mem_we), .rst_n(rst_n),
        .start(start_infer), .feat_flat(feat_flat),
        .mem_we(mem_we), .mem_bank(mem_bank),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .done(infer_done),
        .pred_class(pred_class), .conf_score(conf_score),
        .skipped_macs(skipped_macs), .executed_macs(executed_macs)
    );

endmodule
