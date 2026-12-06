# FPGA-Based Streaming FIR Filter Accelerator

A pipelined 8-tap FIR filter accelerator implemented in SystemVerilog.

## Architecture

- 8-tap FIR filter
- Direct Form architecture
- Signed 16-bit input samples
- Signed 16-bit Q1.15 coefficients
- 40-bit accumulator
- Balanced adder tree
- Three-stage pipeline
- Valid/ready streaming interface
- Rounding and saturation
- Backpressure support

## Verification

The design has been verified using Icarus Verilog.

Functional tests:
- Impulse response
- DC response
- Positive full scale
- Negative full scale
- Alternating input
- Continuous streaming with backpressure

Results:
- 189 accepted inputs
- 189 received outputs
- 0 errors

## Performance

Measured simulation results:

| Metric | Result |
|---|---:|
| Pipeline latency | 3 cycles |
| Input throughput | 1 sample/cycle |
| Output throughput | 1 sample/cycle |
| Test samples | 32 |
| Performance test | PASS |

## Synthesis

Generic synthesis performed using Yosys.

- 7,622 generic logic cells
- 0 reported design problems

These are generic logic cells, not FPGA-specific LUT or DSP utilization figures.

## Tools

- SystemVerilog
- Icarus Verilog
- Verilator
- Yosys
- GTKWave
- Python

## Project status

Functional RTL implementation, simulation and generic synthesis completed.

No physical FPGA implementation or hardware validation has been performed yet.
