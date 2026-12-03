`timescale 1ns / 1ps

module tb_neurosense_soc;
    reg clk = 0, rst_n = 0, adc_valid = 0;
    reg [11:0] adc_data = 0;
    wire host_irq;
    wire [1:0] pmu_state_out;

    reg [31:0] awaddr = 0, wdata = 0, araddr = 0, rdata_cap = 0;
    reg awvalid = 0, wvalid = 0, bready = 0, arvalid = 0, rready = 0;
    wire awready, wready, bvalid, arready, rvalid;
    wire [1:0] bresp, rresp;
    wire [31:0] rdata;

    reg [11:0] adc_mem [0:255];
    integer f, i;
    always #5 clk = ~clk;

    neurosense_soc_top dut (
        .clk(clk), .rst_n(rst_n), .scan_en(1'b0),
        .adc_valid(adc_valid), .adc_data(adc_data),
        .host_irq(host_irq), .pmu_state_out(pmu_state_out),
        .s_axi_awaddr(awaddr), .s_axi_awprot(3'b0), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(4'hF), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_araddr(araddr), .s_axi_arprot(3'b0), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready)
    );

    task axi_write(input [31:0] addr, input [31:0] data);
        begin
            @(posedge clk); awaddr <= addr; wdata <= data; awvalid <= 1; wvalid <= 1; bready <= 1;
            wait(awready && wready);
            @(posedge clk); awvalid <= 0; wvalid <= 0;
            wait(bvalid);
            @(posedge clk); bready <= 0;
        end
    endtask

    task axi_read(input [31:0] addr);
        begin
            @(posedge clk); araddr <= addr; arvalid <= 1; rready <= 1;
            wait(arready);
            @(posedge clk); arvalid <= 0;
            wait(rvalid);
            rdata_cap = rdata;
            @(posedge clk); rready <= 0;
        end
    endtask

    initial begin
        $dumpfile("neurosense_soc_full.vcd");
        $dumpvars(0, tb_neurosense_soc);
        $readmemh("fw/golden_model/sensor_stream.hex", adc_mem);
        #25 rst_n = 1;

        axi_write(32'h08, 32'd5000); // ENERGY_THRESH = 5000
        axi_write(32'h00, 32'h0001); // CTRL: soc_enable = 1

        for (f = 0; f < 8; f = f + 1) begin
            for (i = 0; i < 32; i = i + 1) begin
                @(posedge clk); adc_valid <= 1'b1; adc_data <= adc_mem[f*32 + i];
            end
            @(posedge clk); adc_valid <= 1'b0;
            repeat(180) @(posedge clk); // Wait for sparse inference window
            axi_read(32'h04); // Read STATUS
            $display("Frame %0d | STATUS=0x%02X | PMU=%0d | IRQ=%b | PredCls=%0d",
                     f, rdata_cap[7:0], rdata_cap[1:0], rdata_cap[2], rdata_cap[7:4]);
            if (host_irq) begin
                axi_write(32'h00, 32'h0005); // CTRL: soc_enable=1 | irq_clear=1
                #20;
            end
        end

        axi_read(32'h10); $display("Telemetry TOTAL_CYCLES  = %0d", rdata_cap);
        axi_read(32'h14); $display("Telemetry ACTIVE_CYCLES = %0d", rdata_cap);
        axi_read(32'h18); $display("Telemetry SKIPPED_MACS  = %0d", rdata_cap);
        axi_read(32'h1C); $display("Telemetry EXECUTED_MACS = %0d", rdata_cap);
        $finish;
    end
endmodule
