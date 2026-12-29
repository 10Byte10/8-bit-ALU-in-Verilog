# 8-bit ALU in Verilog

An 8-bit Arithmetic Logic Unit that performs addition, subtraction,multiplication, division, modulus and base-2 logarithm.

Originally done in 2023 for a Digital Logic Design course, as a mix ofhardware ICs and Verilog. The original source was lost, so this is a version
rebuilt in 2026, with the hardware stage modelled in Verilog for simulation.

## Operations

| op  | Operation | How it works |
|-----|-----------|--------------|
| 000 | ADD       | 8-bit subtractor with inverted B and borrow-in |
| 001 | SUB       | 8-bit subtractor |
| 010 | MUL       | 8x8 combinational multiplier, 16-bit output |
| 011 | DIV       | Repeated subtraction, counting the subtractions |
| 100 | MOD       | Value left when the remainder drops below the divisor |
| 101 | LOG2      | floor(log2(a)) built from gates and adders |

## ICs modelled
- 74LS157 multiplexers
- 74LS273 registers
- 7485 magnitude comparators (two cascaded for 8 bits)
- 74590 counter (simplified)

## Interface

| Signal | Direction | Description |
|--------|-----------|-------------|
| clk, rst_n | in | Clock and active-low reset |
| start  | in  | One-clock pulse to begin an operation |
| op     | in  | 3-bit operation select |
| a, b   | in  | 8-bit operands, hold stable until `done` |
| result | out | 16-bit result |
| done   | out | High when the result is ready |
| carry, borrow | out | Flags for ADD and SUB |
| error  | out | Divide by zero, or log of zero |

## Files
- `design.sv` - ALU and its sub-modules
- `testbench.sv` - self-checking testbench

## Running it
With Icarus Verilog:

    iverilog -g2012 design.sv testbench.sv -o alu.out && vvp alu.out

On [EDA Playground](https://www.edaplayground.com): paste the two files into
their panes, choose Icarus Verilog, tick "Open EPWave after run" and click Run.

## Verification
The testbench runs 2,071 tests, including every possible logarithm input, and
all pass under Icarus Verilog.

## Simulation output
```
PASS ADD a=25 b=17 -> result=42 carry=0 borrow=0 error=0
PASS ADD a=200 b=100 -> result=44 carry=1 borrow=0 error=0
PASS SUB a=90 b=35 -> result=55 carry=0 borrow=0 error=0
PASS SUB a=20 b=50 -> result=226 carry=0 borrow=1 error=0
PASS MUL a=12 b=11 -> result=132 carry=0 borrow=0 error=0
PASS MUL a=255 b=255 -> result=65025 carry=0 borrow=0 error=0
PASS DIV a=29 b=4 -> result=7 carry=0 borrow=0 error=0
PASS MOD a=29 b=4 -> result=1 carry=0 borrow=0 error=0
PASS DIV a=7 b=0 -> result=0 carry=0 borrow=0 error=1
PASS LOG a=1 b=0 -> result=0 carry=0 borrow=0 error=0
PASS LOG a=8 b=0 -> result=3 carry=0 borrow=0 error=0
PASS LOG a=255 b=0 -> result=7 carry=0 borrow=0 error=0

2071 tests run, 0 failed
testbench.sv:96: $finish called at 86170000 (1ps)
```

## Waveform
![Simulation waveform](waveform.png)
