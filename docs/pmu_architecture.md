# NeuroSense PMU Architecture, Power States & Wake-Up Latency

## 1. Finite State Machine (FSM) Specification (`rtl/pmu/neurosense_pmu.v`)

| State Name | Encoding | `core_clk_en` | `host_irq` | Active Subsystems | Entry Condition |
| :--- | :---: | :---: | :---: | :--- | :--- |
| **`ST_DEEP_SLEEP`** | `2'b00` | `0` | `0` | AXI4-Lite + Edge Detector | Reset (`!rst_n`), `!soc_enable`, or sub-threshold frame |
| **`ST_SENSE_CAPTURE`** | `2'b01` | `0` | `0` | `sensor_activity_fe` (32-tap L1 energy) | `sample_valid` asserted in `ST_DEEP_SLEEP` |
| **`ST_INFER_ACTIVE`** | `2'b10` | `1` | `0` | `sparse_tensor_core` (RLE INT8 MLP) | `(frame_done && wake_req)` or `force_wake` |
| **`ST_HOST_IRQ`** | `2'b11` | `0` | `1` | Interrupt latch awaiting host ACK | `infer_done && (pred_class != 4'd0)` |

## 2. Cycle-Accurate Wake-Up Latency (`100 MHz` System Clock, `T_clk = 10 ns`)
* **Event-Driven Autonomous Wake-Up (`34 cycles / 340 ns`):**
  1. **Sample 0 Arrival (`1 cycle`):** `ST_DEEP_SLEEP` $\rightarrow$ `ST_SENSE_CAPTURE` on first `sample_valid`.
  2. **Frame Accumulation (`32 cycles`):** `sensor_activity_fe` integrates 32 12-bit ADC samples ($E = \sum |x_n|$) and extracts 16 8-bit temporal features.
  3. **Threshold Trigger (`1 cycle`):** When `frame_done && (E > energy_thresh)`, PMU asserts `core_clk_en = 1` and single-cycle `start_infer = 1`, transitioning to `ST_INFER_ACTIVE`.
* **Host Override Wake-Up (`1 cycle / 10 ns`):** Setting `CTRL.force_wake` (`0x00[3]`) transitions `ST_DEEP_SLEEP` directly to `ST_INFER_ACTIVE` on the next rising clock edge.
* **Zero-Interrupt Noise Rejection:** Frames exceeding `energy_thresh` whose inference classifies as background noise (`pred_class == 4'd0`) return directly to `ST_DEEP_SLEEP` without asserting `host_irq`.
