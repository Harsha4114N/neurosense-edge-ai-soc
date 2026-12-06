# Technical Note: Post-Route Incremental Cross-Row Antenna ECO on SkyWater 130nm

## 1. Root Cause Analysis
During RTL-to-GDSII sign-off of `neurosense_soc_top` (`48,950` standard cells, `55.9%` utilization) on `sky130_fd_sc_hd`, OpenROAD's post-route antenna checker flagged **sidewall area ratio violations (`> 400.0`)** exclusively on **`met1`** at high-fanout multiplexer inputs (`sky130_fd_sc_hd__mux2_1`, `o22a_4`, `a211o_1`).

* **Process Physics:** In SkyWater 130nm, `met1` routes horizontally with a strict sidewall antenna ratio limit of `400.0`, whereas vertical `met2` permits `3,500–15,000`.
* **Why Standard Heuristic Repair Failed:**
  1. Placing `sky130_fd_sc_hd__diode_2` cells in the **same standard-cell row** allowed the detailed router to connect the gate pin to the diode via a long horizontal `met1` segment—violating the `400.0` sidewall limit before reaching the diode.
  2. Re-running full `detailed_route` ripped up all `19,975` nets, curing targeted pins while introducing new `met1` detours elsewhere.

## 2. Incremental OpenDB Tcl ECO Solution
1. **Wire Freezing:** Preserved existing `dbWire` geometries on all `19,970+` DRC/antenna-clean nets so OpenROAD's detailed router treated them as fixed routing blockages.
2. **Cross-Row Diode Placement:** Queried row occupancy (`dbBlock::getRows`) and placed `FIRM` `sky130_fd_sc_hd__diode_2` cells on **adjacent rows ($\Delta Y \neq 0$)** directly above/below violating pins, forcing an immediate vertical via jump onto `met2`.
3. **Guide Bridging & Selective Re-Route:** Attached `dbGuide` bounding boxes on `met1`/`met2`, destroyed `dbWire` only on the violating nets, and executed incremental `detailed_route`.

## 3. Sign-Off Outcome (`tapeout_v15`)
* **OpenROAD Antenna Check:** `0` net violations, `0` pin violations (**Passed**)
* **Magic DRC:** `0` design rule errors (**Passed**)
* **Netgen LVS:** 100% netlist-to-layout match (**Passed**)
