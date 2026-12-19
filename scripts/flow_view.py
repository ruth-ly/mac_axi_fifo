"""Build a standalone waveform from the Icarus +flow dump (standard library only)."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SIM = ROOT / "sim"
# Capture only the signals used in the view. Names are relative to system_top_tb.
SIGNALS = {
    "test": "test_id", "clk": "clk", "rst": "rst", "en": "en", "ready": "ready",
    "a": "a", "b": "b", "product": "dut.u_source.u_mac.product",
    "acc": "dut.u_source.acc", "write1": "dut.u_source.u_fifo.wr_valid",
    "count1": "dut.u_source.u_fifo.count", "full1": "dut.fifo1_full",
    "read1": "dut.fifo1_rd_en", "empty1": "dut.fifo1_empty",
    "tdata": "dut.tdata", "tvalid": "dut.tvalid", "tready": "dut.tready",
    "write2": "dut.fifo2_wr_en", "count2": "dut.u_fifo2.count",
    "read2": "dut.fifo2_rd_en", "head2": "dut.fifo2_rd_data",
    "empty2": "dut.fifo2_empty", "full2": "dut.fifo2_full",
    "pending": "dut.u_display.pending", "visible": "dut.u_display.visible",
    "update": "dut.display_update", "value": "dut.display_value",
    "seg": "seg", "digits": "digit_en",
}


def read_trace():
    names = {"system_top_tb." + path: key for key, path in SIGNALS.items()}
    traces = {key: [] for key in SIGNALS}
    ids = {}
    scope = []
    time = 0
    for line in (SIM / "flow.vcd").read_text(encoding="ascii").splitlines():
        fields = line.split()
        if not fields:
            continue
        if fields[0] == "$scope":
            scope.append(fields[2])
        elif fields[0] == "$upscope":
            scope.pop()
        elif fields[0] == "$var":
            name = ".".join(scope + [fields[4]])
            if name in names:
                ids[fields[3]] = names[name]
        elif line.startswith("#"):
            time = int(line[1:]) // 1000  # 1 ps VCD ticks to ns
        elif line[0] in "b01xz":
            bits, code = line[1:].split() if line[0] == "b" else (line[0], line[1:])
            if code in ids:
                val = None if "x" in bits or "z" in bits else int(bits, 2)
                traces[ids[code]].append([time, val])
    missing = [key for key, events in traces.items() if not events]
    if missing:
        raise ValueError(f"Missing signals: {missing}")
    markers = next(s for s in (ROOT / "waveforms/flow.gtkw").read_text().splitlines()
                   if s.startswith("*-")).split()[2:11]
    if traces["test"] != [[int(t) // 1000, n] for n, t in enumerate(markers, 1)]:
        raise ValueError("GTKWave markers and simulated test boundaries differ")
    return {"end": time, "signals": traces}


if __name__ == "__main__":
    template = (ROOT / "waveforms/flow.template.html").read_text(encoding="utf-8")
    trace = json.dumps(read_trace(), separators=(",", ":"))
    page = template.replace("/*TRACE*/null", trace)
    (SIM / "flow.html").write_text(page, encoding="utf-8")
    print("Created sim/flow.html with nine labeled regions")
