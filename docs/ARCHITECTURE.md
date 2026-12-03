# NeuroSense-SoC: Hardware Microarchitecture Specification

## 1. Problem Statement
Always-on edge sensors (wake-word detection, predictive vibration monitoring, wearable anomaly detection) waste >80% of system energy waking a general-purpose CPU during idle periods and executing redundant zero-valued MAC operations on pruned neural networks.

## 2. Silicon Solution
- **Always-On Activity Front-End:** Computes sliding 32-sample frame energy (`12-bit signed ADC stream`) and extracts a 16-bin `INT8` feature vector without waking the compute core.
- **Glitch-Free Clock-Gating PMU:** Latch-based Integrated Clock Gating (`icg_cell`) isolates `core_clk` in `DEEP_SLEEP` and `SENSE_CAPTURE`, asserting `host_irq` only when a target class (`1, 2, or 3`) is classified.
- **Dual-Sparsity Tensor Core (`16 -> 16 ReLU -> 4`):**
  1. **Static Weight RLE Compression:** 12-bit entries `{skip_zeros[3:0], weight[7:0]}` skip up to 15 consecutive zero weights per cycle.
  2. **Dynamic Activation Operand Isolation:** Zero-valued activations clamp multiplier inputs to `0` to eliminate toggle power.
