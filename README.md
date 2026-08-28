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

## Bug fixed

The original driver drove each transaction and called `item_done()` with no time delay, while the monitor only sampled once every 10ns. Because the sequencer immediately started the next transaction, most of the 10 randomized values were overwritten before the monitor ever captured them — the scoreboard was silently checking far fewer than 10 transactions per run, and the top-level `test::run_phase` only held its objection for `#50`, too short to cover all 10 even if they had been paced correctly.

**Fix:** the driver now holds each transaction for `#10` (matching the monitor's sample window) before calling `item_done()`, and the test's objection window was extended to `#110` so all 10 transactions complete and get scored.

## Running it

This is a UVM testbench and needs a simulator with a UVM class library (e.g. Questa, VCS, Xcelium, or EDA Playground with UVM enabled) — plain Icarus Verilog does not ship UVM support.

On [EDA Playground](https://www.edaplayground.com/):
1. Create a new playground, paste `dut.sv` as the design file and `Test_bench.sv` as the testbench.
2. Select a simulator that supports UVM (e.g. Aldec Riviera-PRO, or Synopsys VCS if available on your plan) and enable the UVM 1.2 library from the "Tools & Simulators" panel.
3. Run — the console will show `DRV`/`MON`/`SCO` log lines and a `TEST Passed` / `test Failed` verdict per transaction.

## Status

RTL and UVM testbench are complete, with the transaction-loss timing bug above fixed. Not yet run through synthesis.
