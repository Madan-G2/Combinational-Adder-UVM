# Combinational-Adder-UVM

A minimal UVM (Universal Verification Methodology) testbench verifying a 4-bit combinational adder.

## DUT

`dut.sv` — a 4-bit + 4-bit combinational adder producing a 5-bit sum, plus the `add_if` interface it's driven through:

```systemverilog
module adder(input [3:0] a, b, output [4:0] y);
  assign y = a + b;
endmodule
```

## Testbench architecture

`Test_bench.sv` implements a standard UVM agent-based environment:

- **`transaction`** — randomized `a`/`b` operands and the observed `y`, registered with the factory via `uvm_field_int` macros.
- **`sequence1`** — generates 10 randomized transactions.
- **`driver`** — pulls each transaction from the sequencer and drives it onto the DUT interface.
- **`monitor`** — samples the interface every 10ns and publishes what it sees to the scoreboard via an analysis port.
- **`scoreboard`** — checks `y == a + b` for every observed transaction and logs pass/fail.
- **`agent`** / **`env`** / **`test`** — standard UVM hierarchy wiring driver+monitor+sequencer into an agent, agent+scoreboard into an env, and the env+sequence into the top-level test.

## Bugs found and fixed

**1. Driver/monitor timing race (transaction loss).** The original driver drove each transaction and called `item_done()` with no time delay, while the monitor only sampled once every 10ns. Because the sequencer immediately started the next transaction, most of the 10 randomized values were overwritten before the monitor ever captured them — the scoreboard was silently checking far fewer than 10 transactions per run.

*Fix:* the driver now holds each transaction for `#10` (matching the monitor's sample window) before calling `item_done()`.

**2. Objection window mismatch.** `test::run_phase` originally dropped its objection after a flat `#50`, too short a window even for the corrected pacing. The first fix attempt over-corrected to `#110` *after* `gen.start()` returned — but `gen.start()` already blocks until the full sequence finishes (~100ns with the new pacing), so that added a second, redundant 100ns+ window where the monitor kept re-sampling the last transaction's now-stale, unchanging values (confirmed on hardware: this produced 21 monitor/scoreboard events instead of 10 for a 10-item sequence).

*Fix:* reduced the post-`gen.start()` wait to `#15` — just enough margin for the final sample to settle, since `gen.start()` already accounts for the full sequence duration.

## Running it

This is a UVM testbench and needs a simulator with a UVM class library — plain Icarus Verilog does not ship UVM support. Verified working on **Synopsys VCS** (X-2025.06-SP1) with the bundled UVM-1.2 library; should also work on Questa, Xcelium, or EDA Playground with a UVM-enabled simulator (note: EDA Playground's anonymous/free Riviera-PRO tier currently blocks UVM phasing behind a licensed tier — sign in with a free account to get a working license, or use Vivado's XSIM, which bundles UVM 1.2 with no extra license since the 2020.1 release).

Example (Vivado XSIM):
```
xvlog -sv -L uvm dut.sv Test_bench.sv
xelab -L uvm work.add_tb -s add_tb_sim
xsim add_tb_sim -R
```

Expected output: 10x `[seq1]`/`[DRV]` transaction lines, 10x `[MON]`/`[SCO]` sample lines, and 10x `TEST Passed`, ending in `UVM_ERROR : 0` in the report summary.

## Verification history

- **Fix 1 (driver/monitor pacing)** was run on Synopsys VCS X-2025.06-SP1 with UVM-1.2 and confirmed 10/10 `TEST Passed` — but also surfaced the objection-window bug above (21 MON/SCO events instead of 10, from re-sampling a stale final transaction).
- **Fix 2 (objection window, `#15`)** has not been re-run yet. Expected report-summary counts for a clean pass: `[DRV] 10`, `[seq1] 10`, `[MON] 10`, `[SCO] 20` (2 log lines per scoreboard check), `UVM_ERROR : 0`. Please re-run and confirm — if the counts don't match this expectation, paste the log back and I'll dig further.

## Status

RTL and UVM testbench are complete. The transaction-loss race (fix 1) is fixed and verified on VCS. The objection-window bug (fix 2) is fixed but **not yet re-verified** — pending a fresh run. Not yet run through synthesis.
