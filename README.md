# MAC to Display over AXI4-Stream

A **SystemVerilog** design that multiplies two unsigned 8-bit inputs, accumulates a 32-bit running sum, and displays each result in decimal. Two FIFOs let the MAC run ahead while the display updates at a human-readable rate.

[Quick start](#quick-start) · [Waveform walkthrough](#waveform-walkthrough) · [Verification](#verification) · [RTL reference](#rtl-reference)

![The MAC feeds an eight-word FIFO. An AXI4-Stream master and slave move results into a second FIFO for a decimal display showing 152.](docs/datapath.svg)

**Simulation status** · Seven self-checking testbenches and a nine-part waveform demo. Board selection, FPGA pin constraints, synthesis, and hardware timing verification are still pending.

## Quick start

On Windows, put **Icarus Verilog** (`iverilog` and `vvp`) on your `PATH`. Add **GTKWave** for the desktop viewer or **Python 3** for the interactive HTML viewer. The HTML generator uses only the Python standard library.

**Double-click [Run Waveform.bat](Run%20Waveform.bat)** in your local copy to compile the system, run the short demo, and open its labeled GTKWave layout.

To explore the same simulation in a browser, run these commands from the project root in PowerShell.

```powershell
.\scripts\run.bat flow html
Start-Process .\sim\flow.html
```

Select a numbered test to zoom in. Move over a trace to inspect its value, click to lock the cursor, and use **←** or **→** to step one clock cycle. Press **Esc** to return to the overview.

| Task | PowerShell command |
| --- | --- |
| Run all seven testbenches | `.\scripts\run.bat all` |
| Open the labeled demo in GTKWave | `.\scripts\run.bat flow wave` |
| Inspect the full system test | `.\scripts\run.bat system_top wave` |
| Check the display pins | `.\scripts\run.bat display_controller wave` |

<details>
<summary><strong>Compile and simulate manually</strong></summary>

Run each command from PowerShell, stopping if a step fails. The compiler looks for matching module filenames in `rtl/`. Running `vvp` inside `sim/` keeps the generated waveform there.

```powershell
New-Item -ItemType Directory -Force sim
iverilog -g2012 -Wall -s system_top_tb -y rtl -Y .sv -o sim/system_top_tb.vvp testbench/system_top_tb.sv
Push-Location sim
vvp system_top_tb.vvp +flow
Pop-Location
gtkwave sim/flow.vcd waveforms/flow.gtkw
```

For the full regression, omit `+flow` and open `sim/system_top_tb.vcd` with `waveforms/system_top_tb.gtkw`. The two runs use different stimulus and marker times.

</details>

## Waveform walkthrough

### Follow one result from input to display

The first four accepted operations produce **20 → 38 → 52 → 152**. The disabled input is a useful check. The multiplier still computes 64, but the accumulator holds at 52 and no extra word enters FIFO 1.

| Input | Running sum | Demo display update | Full test display update |
| --- | ---: | ---: | ---: |
| 5 × 4 | 20 | 515 ns | 365 ns |
| 3 × 6 | 38 | 995 ns | 845 ns |
| 2 × 7 | 52 | 1,475 ns | 1,325 ns |
| 8 × 8 with `en = 0` | 52 | — | — |
| 10 × 10 | 152 | 1,955 ns | 1,805 ns |

### See how backpressure works

At the start of **test 6**, FIFO 2 is full. The master keeps `tvalid` high and holds `tdata` at **162** until the slave can accept it. The preview follows three consecutive rising edges as the stream resumes in **test 7**.

![Waveform from 2650 to 2710 ns showing FIFO 2 freeing a slot, AXI transferring 162, and the MAC accepting the waiting input.](docs/handshake.svg)

| Rising edge | What happens |
| ---: | --- |
| **2,675 ns** | The display reads FIFO 2. A slot opens and the slave raises `tready`. |
| **2,685 ns** | Both `tvalid` and `tready` are high. FIFO 1 pops **162** and FIFO 2 stores it. The next word, 163, appears on `tdata`. |
| **2,695 ns** | The MAC accepts the waiting 7 × 6 input once. The sum advances from 170 to **212**. |

<details>
<summary><strong>All nine test regions and their GTKWave markers</strong></summary>

The [saved layout](waveforms/flow.gtkw) follows the data path from top to bottom. Use `test_id` to identify the current test. Each marker indicates the start of a region.

| Test | Time (ns) | What to check |
| --- | ---: | --- |
| 1 · RST | 0–160 | Both FIFOs start empty and the display is blank. |
| 2 · MAC | 160–320 | The first three AXI transfers carry 20, 38, and 52. |
| 3 · OFF | 320–480 | The MAC ignores the disabled 8 × 8 input. |
| 4 · Display | 480–2,160 | The fourth input adds 100. All four results appear in order. |
| 5 · Fill | 2,160–2,340 | Both FIFO counts reach eight. |
| 6 · Stall | 2,340–2,670 | The AXI word and the waiting MAC inputs stay stable. |
| 7 · Go | 2,670–2,840 | A display read lets the stream and the MAC advance. |
| 8 · CLR | 2,840–3,000 | Reset clears 18 outstanding results and blanks the display. |
| 9 · Restart | 3,000–3,520 | The first result after reset is 255 × 255 = 65,025. |

</details>

## Verification

Run any target with `.\scripts\run.bat <target>`. Append `wave` to open the corresponding GTKWave layout. The [runner](scripts/run.bat) stops on compilation or simulation failure.

| Target | Checks |
| --- | --- |
| [`mac`](testbench/mac_tb.sv) | Enable, reset priority, zero operands, and 32-bit wraparound |
| [`fifo`](testbench/fifo_tb.sv) | All 36 occupancy and request combinations, ordering, overflow, underflow, and pointer wraparound |
| [`mac_fifo_top`](testbench/mac_fifo_top_tb.sv) | Accumulation, pending results, FIFO writes, and ordered readback |
| [`axi_master`](testbench/axi_master_tb.sv) | Stable data during stalls and one FIFO read per handshake |
| [`axi_slave`](testbench/axi_slave_tb.sv) | Write gating, full FIFO recovery, and randomized traffic |
| [`display_controller`](testbench/display_controller_tb.sv) | Segment patterns, digit selection, leading zeros, truncation, and both polarities |
| [`system_top`](testbench/system_top_tb.sv) | End-to-end ordering, backpressure through both FIFOs, reset during conversion, and recovery |

The full system test accepts **72** operand pairs. It displays **54** results and deliberately clears **18** on reset. Those 18 consist of eight words in each FIFO, one pending MAC result, and one active display conversion.

## RTL reference

The [top module](rtl/system_top.sv) uses one clock and an active-high synchronous reset. Assert `rst` across a rising edge before sending inputs.

| Stage | Interface and timing |
| --- | --- |
| [MAC](rtl/mac.sv) and [input control](rtl/mac_fifo_top.sv) | Accept `a` and `b` on a rising edge with `en && ready`. Hold all three inputs stable while stalled. The sum wraps modulo 2³². |
| [FIFO 1 and FIFO 2](rtl/fifo.sv) | Each instance stores eight 32-bit words. The head is available before the read edge. Ignore `rd_data` while empty. A read from a full FIFO frees space for the following cycle. |
| [AXI master](rtl/axi_master.sv) and [slave](rtl/axi_slave.sv) | A rising edge with `tvalid && tready` moves one 32-bit word between FIFOs. |
| [Display controller](rtl/display_controller.sv) | Converts each word to decimal in 32 clocks, updates all digits together, and holds the last result while idle. |

<details>
<summary><strong>Display parameters, pin order, and simulation timing</strong></summary>

| Parameter | Default | Purpose |
| --- | --- | --- |
| `CLK_HZ` | 100,000,000 | Clock rate used to calculate default timing |
| `DIGITS` | 8 | Number of multiplexed digits, from 1 to 10 |
| `HOLD_CYCLES` | `CLK_HZ` | Minimum read interval, one second by default |
| `SCAN_CYCLES` | `CLK_HZ / (200 * DIGITS)`, minimum 1 | Clock cycles per digit slot |
| `SEG_ACTIVE_LOW` | 1 | A low output lights a segment |
| `DIGIT_ACTIVE_LOW` | 1 | A low output selects a digit |

The eight segment lines use `seg[7:0] = {dp,g,f,e,d,c,b,a}`. The units digit uses `digit_en[0]`. The controller blanks leading zeros. When a value exceeds the available digits, the leftmost decimal point lights and the display shows the least significant digits. Use `DIGITS=10` to fit any unsigned 32-bit value.

Use positive timing intervals. Conversion limits reads to one every 33 clocks. Allow at least `DIGITS * SCAN_CYCLES` clocks per value for a full scan.

The system testbench accelerates the display with a 10 ns clock, 48 clocks between reads, and two clocks per digit. Watch `dut.display_update` for the one-cycle pulse that accompanies each refresh of `dut.display_value`.

</details>

### Repository layout

[`rtl/`](rtl/) hardware modules · [`testbench/`](testbench/) simulation checks · [`scripts/`](scripts/) runner and HTML generator · [`waveforms/`](waveforms/) viewer layouts · [`docs/`](docs/) diagrams

The runner creates `sim/` locally. Generated simulation files and the interactive HTML output stay out of Git.
