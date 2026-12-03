`timescale 1ns / 1ps

module axi4_lite_slave (
    input  wire        aclk,
    input  wire        aresetn,
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [31:0] s_axi_awaddr,
    input  wire [2:0]  s_axi_awprot,
    input  wire        s_axi_awvalid,
    output reg         s_axi_awready,
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output reg         s_axi_wready,
    output reg  [1:0]  s_axi_bresp,
    output reg         s_axi_bvalid,
    input  wire        s_axi_bready,
    input  wire [31:0] s_axi_araddr,
    input  wire [2:0]  s_axi_arprot,
    input  wire        s_axi_arvalid,
    output reg         s_axi_arready,
    output reg  [31:0] s_axi_rdata,
    output reg  [1:0]  s_axi_rresp,
    output reg         s_axi_rvalid,
    input  wire        s_axi_rready,
    /* verilator lint_on UNUSEDSIGNAL */
    output reg         soc_enable,
    output reg         soft_reset,
    output reg         irq_clear,
    output reg         force_wake,
    output reg  [23:0] energy_thresh,
    output reg         mem_we,
    output reg  [1:0]  mem_bank,
    output reg  [7:0]  mem_addr,
    output reg  [11:0] mem_wdata,
    input  wire [1:0]  pmu_state,
    input  wire        host_irq,
    input  wire [3:0]  pred_class,
    input  wire [15:0] conf_score,
    input  wire [31:0] total_cycles,
    input  wire [31:0] active_cycles,
    input  wire [31:0] skipped_macs,
    input  wire [31:0] executed_macs
);

    reg [5:0] awaddr_lat;
    wire wr_en = s_axi_awvalid && s_axi_wvalid && !s_axi_bvalid;
    wire rd_en = s_axi_arvalid && !s_axi_rvalid;

    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_awready <= 1'b0; s_axi_wready <= 1'b0;
            s_axi_bvalid  <= 1'b0; s_axi_bresp  <= 2'b00;
            s_axi_arready <= 1'b0; s_axi_rvalid <= 1'b0;
            s_axi_rresp   <= 2'b00; s_axi_rdata <= 32'd0;
            soc_enable <= 1'b0; soft_reset <= 1'b0;
            irq_clear  <= 1'b0; force_wake <= 1'b0;
            energy_thresh <= 24'd5000;
            mem_we <= 1'b0; mem_bank <= 2'd0; mem_addr <= 8'd0; mem_wdata <= 12'd0;
            awaddr_lat <= 6'd0;
        end else begin
            irq_clear <= 1'b0;
            mem_we    <= 1'b0;
            s_axi_awready <= wr_en;
            s_axi_wready  <= wr_en;

            if (wr_en) begin
                awaddr_lat   <= s_axi_awaddr[5:0];
                s_axi_bvalid <= 1'b1;
                case (s_axi_awaddr[5:2])
                    4'h0: begin
                        soc_enable <= s_axi_wdata[0];
                        soft_reset <= s_axi_wdata[1];
                        irq_clear  <= s_axi_wdata[2];
                        force_wake <= s_axi_wdata[3];
                    end
                    4'h2: energy_thresh <= s_axi_wdata[23:0];
                    4'h8: begin
                        mem_bank <= s_axi_wdata[1:0];
                        mem_addr <= s_axi_wdata[9:2];
                    end
                    4'h9: begin
                        mem_wdata <= s_axi_wdata[11:0];
                        mem_we    <= 1'b1;
                    end
                    default: ;
                endcase
            end else if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end

            s_axi_arready <= rd_en;
            if (rd_en) begin
                s_axi_rvalid <= 1'b1;
                case (s_axi_araddr[5:2])
                    4'h0: s_axi_rdata <= {28'd0, force_wake, 1'b0, soft_reset, soc_enable};
                    4'h1: s_axi_rdata <= {24'd0, pred_class, (pmu_state == 2'd2), host_irq, pmu_state};
                    4'h2: s_axi_rdata <= {8'd0, energy_thresh};
                    4'h3: s_axi_rdata <= {{16{conf_score[15]}}, conf_score};
                    4'h4: s_axi_rdata <= total_cycles;
                    4'h5: s_axi_rdata <= active_cycles;
                    4'h6: s_axi_rdata <= skipped_macs;
                    4'h7: s_axi_rdata <= executed_macs;
                    4'h8: s_axi_rdata <= {22'd0, mem_addr, mem_bank};
                    default: s_axi_rdata <= 32'd0;
                endcase
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end
endmodule
