import os, subprocess, json
import numpy as np

ROOT = os.path.abspath(".")
PDK_VER = "/home/n_harsha/.volare/volare/sky130/versions/0fe599b2afb6708d281543108caf8310912f54af/sky130A/libs.ref/sky130_fd_sc_hd/verilog"
PDK_LIB = "/home/n_harsha/.volare/volare/sky130/versions/0fe599b2afb6708d281543108caf8310912f54af/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib"
RUN_DIR = f"{ROOT}/openlane/neurosense_soc_top/runs/tapeout_v15/final"
NL_V    = f"{RUN_DIR}/nl/neurosense_soc_top.nl.v"
SPEF    = f"{RUN_DIR}/spef/nom/neurosense_soc_top.nom.spef"
SDC     = f"{ROOT}/openlane/neurosense_soc_top/base.sdc"
WORK    = f"{ROOT}/signoff/power_sweep"

def gen_rle_mem(sparsity_pct, seed=42):
    rng = np.random.default_rng(seed)
    def make_mat(rows, cols):
        W = rng.integers(-64, 64, size=(rows, cols), dtype=np.int8)
        W[W == 0] = 1
        W[rng.random((rows, cols)) < (sparsity_pct / 100.0)] = 0
        out = []
        for r in W:
            entries, z = [], 0
            for val in r:
                w = int(val)
                if w == 0 and z < 15: z += 1
                else:
                    entries.append(((z & 0xF) << 8) | (w & 0xFF))
                    z = 0
            while len(entries) < 16: entries.append(0xF00)
            out.extend(entries[:16])
        return out
    return make_mat(16, 16), make_mat(4, 16)
TB_TMPL = """`timescale 1ns / 1ps
module tb_gls_power;
    reg clk = 0, rst_n = 0, adc_valid = 0;
    reg [11:0] adc_data = 0;
    wire host_irq;
    wire [1:0] pmu_state_out;
    reg [31:0] awaddr = 0, wdata = 0, araddr = 0;
    reg awvalid = 0, wvalid = 0, bready = 0, arvalid = 0, rready = 0;
    wire awready, wready, bvalid, arready, rvalid;
    wire [1:0] bresp, rresp;
    wire [31:0] rdata;
    reg [11:0] w1_hex [0:255], w2_hex [0:63], adc_mem [0:127];
    integer i, f;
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
    task axi_wr(input [31:0] a, input [31:0] d);
        begin
            @(posedge clk); #1 awaddr <= a; wdata <= d; awvalid <= 1; wvalid <= 1; bready <= 1;
            wait(awready && wready);
            @(posedge clk); #1 awvalid <= 0; wvalid <= 0;
            wait(bvalid);
            @(posedge clk); #1 bready <= 0;
        end
    endtask

    initial begin
        $readmemh("{w1_file}", w1_hex);
        $readmemh("{w2_file}", w2_hex);
        $readmemh("{adc_file}", adc_mem);
        #35 rst_n = 1;
        for (i = 0; i < 256; i = i + 1) begin
            axi_wr(32'h20, {{22'd0, i[7:0], 2'd0}});
            axi_wr(32'h24, {{20'd0, w1_hex[i]}});
        end
        for (i = 0; i < 64; i = i + 1) begin
            axi_wr(32'h20, {{22'd0, i[7:0], 2'd2}});
            axi_wr(32'h24, {{20'd0, w2_hex[i]}});
        end
        axi_wr(32'h08, 32'd5000);
        axi_wr(32'h00, {ctrl_val});
        #40;
        $dumpfile("{vcd_file}");
        $dumpvars(0, dut);
        for (f = 0; f < 4; f = f + 1) begin
            for (i = 0; i < 32; i = i + 1) begin
                @(posedge clk); #1 adc_valid <= 1'b1; adc_data <= adc_mem[f*32 + i];
            end
            @(posedge clk); #1 adc_valid <= 1'b0;
            repeat(220) @(posedge clk);
            if (host_irq) begin axi_wr(32'h00, {clr_val}); #20; end
        end
        $dumpoff;
        $finish;
    end
endmodule
"""
adc_active = [f"{int(round((20 if f==0 else 1100)*np.sin(2*np.pi*t/8.0)))&0xFFF:03X}" for f in range(4) for t in range(32)]
open(f"{WORK}/adc_mixed.hex", "w").write("\n".join(adc_active) + "\n")
open(f"{WORK}/adc_sleep.hex", "w").write("\n".join(["005"]*128) + "\n")

def run_case(tag, sparsity, mode):
    w1, w2 = gen_rle_mem(sparsity)
    w1_f, w2_f = f"{WORK}/w1_{tag}.hex", f"{WORK}/w2_{tag}.hex"
    open(w1_f, "w").write("\n".join(f"{x:03X}" for x in w1) + "\n")
    open(w2_f, "w").write("\n".join(f"{x:03X}" for x in w2) + "\n")
    adc_f = f"{WORK}/adc_sleep.hex" if mode == "sleep" else f"{WORK}/adc_mixed.hex"
    ctrl, clr = ("32'h0009", "32'h000D") if mode == "ungated" else ("32'h0001", "32'h0005")
    vcd_f, tb_f, vvp_f = f"{WORK}/{tag}.vcd", f"{WORK}/tb_{tag}.v", f"{WORK}/sim_{tag}.vvp"
    open(tb_f, "w").write(TB_TMPL.format(w1_file=w1_f, w2_file=w2_f, adc_file=adc_f, ctrl_val=ctrl, clr_val=clr, vcd_file=vcd_f))
    subprocess.run(["iverilog", "-g2012", "-DFUNCTIONAL", "-DUNIT_DELAY=#1", "-o", vvp_f, f"{PDK_VER}/primitives.v", f"{PDK_VER}/sky130_fd_sc_hd.v", NL_V, tb_f], check=True)
    subprocess.run(["vvp", vvp_f], check=True, stdout=subprocess.DEVNULL)
    tcl_f = f"{WORK}/sta_{tag}.tcl"
    open(tcl_f, "w").write(f"read_liberty {PDK_LIB}\nread_verilog {NL_V}\nlink_design neurosense_soc_top\nread_sdc {SDC}\nread_spef {SPEF}\nread_vcd -scope tb_gls_power/dut {vcd_f}\nreport_power\nexit\n")
    res = subprocess.run(["docker", "run", "--rm", "-v", "/home/n_harsha:/home/n_harsha", "ghcr.io/efabless/openlane2:2.3.10", "sta", "-no_splash", "-exit", tcl_f], capture_output=True, text=True, check=True)
    for line in res.stdout.splitlines():
        if line.strip().startswith("Total"):
            p = line.split()
            print(f"{tag:15s} | Int={float(p[1])*1e3:6.3f} mW | Sw={float(p[2])*1e3:6.3f} mW | Leak={float(p[3])*1e6:6.2f} uW | Tot={float(p[4])*1e3:6.3f} mW")
            return [float(p[1])*1e3, float(p[2])*1e3, float(p[3])*1e3, float(p[4])*1e3]

cases = [("sleep_gated",75,"sleep"),("sp00_gated",0,"gated"),("sp25_gated",25,"gated"),("sp50_gated",50,"gated"),("sp75_gated",75,"gated"),("sp90_gated",90,"gated"),("sp00_ungated",0,"ungated"),("sp75_ungated",75,"ungated")]
json.dump({t: run_case(t, s, m) for t, s, m in cases}, open(f"{WORK}/power_results.json", "w"), indent=2)
