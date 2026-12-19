# MAC to AXI4-Stream display

Each accepted pair of unsigned 8-bit operands produces one 32-bit running sum.
The design uses one clock and an active-high synchronous reset.

```text
a, b -> MAC -> FIFO 1 -> AXI4-Stream master -> slave -> FIFO 2 -> decimal display
        |___________|                                   |
         mac_fifo_top                       second instance of fifo
```

## Run on Windows

Put Icarus Verilog (`iverilog` and `vvp`) on PATH. GTKWave is only needed to view traces.
Double-click **Run Waveform.bat** to compile and simulate the complete system and open its saved view.
From PowerShell in the project directory, use these commands for the full suite, a single test, or a waveform.

```powershell
.\scripts\run.bat all
.\scripts\run.bat mac
.\scripts\run.bat system_top wave
.\scripts\run.bat display_controller wave
```

The test names are `mac`, `fifo`, `mac_fifo_top`, `axi_master`, `axi_slave`,
`display_controller` and `system_top`. Append `wave` to any single test.
A failed compilation or test stops the runner and returns a nonzero exit status.

To run the system manually, use the following commands one at a time. Stop if a command fails.

```powershell
New-Item -ItemType Directory -Force sim
iverilog -g2012 -Wall -s system_top_tb -y rtl -Y .sv -o sim/system_top_tb.vvp testbench/system_top_tb.sv
Push-Location sim
vvp system_top_tb.vvp
Pop-Location
gtkwave sim/system_top_tb.vcd waveforms/system_top_tb.gtkw
```

The compiler finds modules by filename in `rtl/`. Run `vvp` inside `sim/` because the testbenches
write their VCDs in the current directory. Git ignores `sim/`, `*.vvp`, `*.vcd` and `*.fst`.
Keep the source files in `rtl/`, tests in `testbench/` and GTKWave layouts in `waveforms/`.

## Read the system waveform

The first four markers show the results from the original MAC example.
The disabled 8 × 8 input produces no extra word.

| Display update | Accepted operation | Running sum |
| --- | --- | ---: |
| 365 ns | 5 × 4 | 20 |
| 845 ns | 3 × 6 | 38 |
| 1325 ns | 2 × 7 | 52 |
| 1805 ns | 10 × 10 | 152 |

The system test uses a 10 ns clock, 48 clocks between FIFO 2 reads and two clocks per scan slot.
It then fills both FIFOs, stalls the input, drains in order, resets with 18 results in flight and
checks recovery. The separate display test checks the actual segment and digit patterns.

## Interfaces and timing

- Assert `rst` across a rising edge before sending data. Reset clears the accumulator, buffered
  results and pending conversion, and blanks the display.
- An input is accepted on a rising edge with `en && ready`. Keep `en`, `a` and `b` stable
  during backpressure. The accumulator wraps modulo 2^32. It can hold one pending result.
- Each FIFO holds eight words and exposes its head before the read edge. Ignore data while empty.
  A full FIFO accepts a new write starting on the cycle after a read frees space.
- The internal stream uses `tvalid`, `tready` and 32-bit `tdata`. A handshake pops FIFO 1
  and pushes FIFO 2 on the same edge. All blocks share the same clock.
- The display reads one word, converts it to decimal over 32 clocks, then updates all digits
  together. It retains the previous value during conversion and the last value while idle.
  `dut.display_update` pulses for one cycle when `dut.display_value` changes or is refreshed.

## Display configuration

The top module is `rtl/system_top.sv`. Defaults are examples for simulation, with no board pin assignments.

| Parameter | Default | Meaning |
| --- | --- | --- |
| `CLK_HZ` | 100000000 | Assumed clock rate for default timing |
| `DIGITS` | 8 | Number of multiplexed digits, 1 through 10 |
| `HOLD_CYCLES` | `CLK_HZ` | Minimum interval between reads, normally one second |
| `SCAN_CYCLES` | `CLK_HZ / (200 * DIGITS)`, minimum 1 | Clocks per digit slot |
| `SEG_ACTIVE_LOW` | 1 | Low lights a segment |
| `DIGIT_ACTIVE_LOW` | 1 | Low selects a digit |

Use positive intervals. Conversion limits reads to at most one every 33 clocks.
Allow at least `DIGITS * SCAN_CYCLES` clocks per value for a full scan.
The eight segment lines are `seg[7:0] = {dp,g,f,e,d,c,b,a}`. The units digit uses
`digit_en[0]`. Leading zeros are blanked. Values wider than the display show their
least significant digits with the leftmost decimal point lit. Set `DIGITS=10` to fit
every unsigned 32-bit value. This indicator reports display truncation only.

FPGA pin constraints, actual clock and polarity selection, synthesis and timing checks
are deferred until a target board is selected.
