# NeuroSense-SoC: Always-On Sparsity-Aware Edge-AI Silicon (RTL-to-GDSII)

An end-to-end **Always-On Edge-AI System-on-Chip (SoC)** designed in synthesizable Verilog, verified bit-exact against a pruned INT8 neural network golden model, and physically implemented from **RTL to GDSII** on the **SkyWater 130nm (`sky130_fd_sc_hd`)** PDK using **OpenLane 2 (`v2.3.10`)**.

## Problem Solved
Always-on edge devices (acoustic wake-word engines, wearable health monitors, industrial vibration sensors) waste >80% of system energy waking a host CPU during background silence and executing redundant zero-valued MAC operations on pruned neural networks. **NeuroSense-SoC** solves both bottlenecks in dedicated silicon:
1. **Zero-CPU Activity Front-End (`sensor_activity_fe`):** Continuously ingests 12-bit signed ADC samples, computes 32-sample sliding frame energy, extracts a 16-bin `INT8` feature vector, and gates out background noise before waking downstream compute.
2. **Autonomous Power Management Unit (`neurosense_pmu`):** Drives a 4-state FSM (`DEEP_SLEEP` -> `SENSE_CAPTURE` -> `INFER_ACTIVE` -> `HOST_IRQ`), keeping the Tensor Core clock-gated during silence and raising `host_irq` only when a target event class (`1–3`) is detected.
3. **Dual-Sparsity INT8 Tensor Core (`sparse_tensor_core`):** Combines **4-bit Zero-Run-Length Encoding (RLE)** (`{skip[3:0], weight[7:0]}`) to jump over pruned weights in zero cycles with **Dynamic Activation Operand Isolation** to clamp multiplier inputs to zero whenever activations equal zero.
4. **32-Bit AXI4-Lite Host Interface (`axi4_lite_slave`):** Memory-mapped control, dynamic weight programming, and live hardware telemetry counters.

## Closed-Loop Verification & Sparsity Benchmarks
Verified across an 8-frame sensor stream (`fw/golden_model/sparse_model_gen.py` vs. `tb/soc/tb_neurosense_soc.v`):
- **Model Weight Sparsity:** `68.0%` Layer-1 static sparsity, `64.1%` Layer-2 static sparsity
- **Dynamic Compute Reduction:** **`1,424` skipped MACs** vs. **`496` executed MACs** (**74.2% MAC reduction**)
- **Always-On Duty Cycle:** **`732 / 1,769` active core cycles** (**58.6% clock-gated sleep savings**)

## SkyWater 130nm Silicon Sign-Off (`neurosense_soc_top`)
| Metric | Result | Status |
| :--- | :---: | :---: |
| **Process / Standard Cell Library** | SkyWater 130nm (`sky130_fd_sc_hd`) | Verified |
| **Standard Cell Instance Count** | `46,784` cells | Clean |
| **Die Dimensions (`W × H`)** | `718.80 µm × 729.52 µm` (`0.524 mm²`) | Clean |
| **Core Area & Utilization** | `500,330 µm²` (`63.09%`) | Clean |
| **Total Routed Wirelength** | `860.97 mm` (`860,970 µm`) | Clean |
| **Nominal Setup WNS (`40 MHz` / `25 ns`)** | `0.00 ns` (`0` violations; `33.0 MHz` SS max) | **Passed** |
| **Multi-Corner Hold Violations** | `0` across all PVT corners | **Passed** |
| **Total Active Inference Power** | `18.36 mW` (clock-gated idle) | Verified |
| **Physical Verification** | Magic DRC (`0` errors) & Netgen LVS | **100% Passed** |

## Repository Structure
- `rtl/` — Modular synthesizable Verilog (`frontend/`, `pmu/`, `core/`, `bus/`, `top/`)
- `tb/` — Unit and full-chip closed-loop AXI4-Lite testbenches (`unit/`, `soc/`)
- `fw/golden_model/` — Quantized sparse INT8 training, RLE `.hex` encoder, and bit-exact reference
- `openlane/neurosense_soc_top/` — OpenLane 2 configuration (`config.json`) and SDC constraints (`base.sdc`)
- `signoff/` — Archived `metrics_sky130.json` and `manufacturability.rpt`

## Silicon Verification & Physical Layout Gallery
### 1. Full-SoC Closed-Loop Waveform (GTKWave)
![Closed-Loop SoC Waveform](01_soc_closed_loop_waveform.jpeg)

### 2. SkyWater 130nm Sign-Off & PPA Summary
![OpenLane Sign-Off Summary](02_openlane_signoff_summary.jpeg)

### 3. Routed Silicon Die Layout (KLayout — 46,784 Cells, 0.524 mm²)
![KLayout Sky130 GDSII Layout](03_klayout_sky130_gdsii.jpeg)

## 4. Post-Layout Gate-Level VCD Power & Formal Verification

Replacing vectorless default power estimates (`15.20 mW`), post-route gate-level simulations (`neurosense_soc_top.nl.v` + `nom.spef`) were annotated in **OpenSTA (`read_vcd`)** across **0%–90% weight sparsity** at `1.8 V`, `100 MHz` (`tt_025C_1v80`):

![Post-Layout VCD Power vs Sparsity](docs/power_vs_sparsity.png)

| Operating Mode / Sparsity | Internal | Switching | Leakage | Total Power | Compute Dynamic ($\Delta P$) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Always-On Sleep / Sense** | 10.80 mW | 3.26 mW | 0.18 µW | **14.00 mW** | **0.00 mW** (Clock-tree floor) |
| **Active Inference (90% Sparse)** | 10.80 mW | 3.31 mW | 0.18 µW | **14.10 mW** | **0.10 mW (-85.7%)** |
| **Active Inference (75% Sparse)** | 10.80 mW | 3.39 mW | 0.18 µW | **14.20 mW** | **0.20 mW (-71.4%)** |
| **Active Inference (0% Dense)** | 11.00 mW | 3.74 mW | 0.18 µW | **14.70 mW** | **0.70 mW (Baseline)** |

* **PMU Power States & Latency Spec:** [`docs/pmu_architecture.md`](docs/pmu_architecture.md) (`34-cycle / 340 ns` autonomous event wake-up, `1-cycle` host override)
* **Post-Route Antenna ECO Technical Note:** [`docs/antenna_eco_note.md`](docs/antenna_eco_note.md)
* **Formal Verification & Constrained-Random RLE:** [`formal/pmu_formal.sv`](formal/pmu_formal.sv), [`scripts/verify_random_rle.py`](scripts/verify_random_rle.py)
