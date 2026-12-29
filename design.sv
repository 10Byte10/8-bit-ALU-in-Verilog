// 8-bit ALU - structural/behavioral Verilog model
// op: 000 ADD, 001 SUB, 010 MUL, 011 DIV, 100 MOD, 101 LOG2
`timescale 1ns/1ps

// ---------------- Basic gates and adders ----------------
module and_gate (input a1, input a2, output out2);
  assign out2 = a1 & a2;
endmodule

module xnor_gate (input i1, input i2, output out3);
  assign out3 = ~(i1 ^ i2);
endmodule

module xor_gate (input a, input b, output out1);
  assign out1 = a ^ b;
endmodule

module half_adder (input inp1, input inp2, output s, output c);
  assign s = inp1 ^ inp2;
  assign c = inp1 & inp2;
endmodule

module full_adder (input in1, input in2, input cin, output sum, output carry);
  wire wire1 = in1 ^ in2;
  wire wire2 = in1 & in2;
  wire wire3 = wire1 & cin;
  assign sum   = wire1 ^ cin;
  assign carry = wire2 | wire3;
endmodule

// ---------------- Models of the hardware ICs ----------------
// 8-bit subtractor: diff = a - b - bin
module subtractor8 (input [7:0] a, input [7:0] b, input bin,
                    output [7:0] diff, output bout);
  assign {bout, diff} = {1'b0, a} - {1'b0, b} - {8'b0, bin};
endmodule

// 74LS157: quad 2-to-1 multiplexer (enable is active low)
module mux_74157 (input [3:0] a, input [3:0] b, input sel, input en_n,
                  output [3:0] y);
  assign y = en_n ? 4'b0000 : (sel ? b : a);
endmodule

// 8-bit 2-to-1 mux built from two 74LS157
module mux8 (input [7:0] a, input [7:0] b, input sel, output [7:0] y);
  mux_74157 lo (.a(a[3:0]), .b(b[3:0]), .sel(sel), .en_n(1'b0), .y(y[3:0]));
  mux_74157 hi (.a(a[7:4]), .b(b[7:4]), .sel(sel), .en_n(1'b0), .y(y[7:4]));
endmodule

// 74LS273: octal D register with asynchronous active-low clear
module reg_74273 (input clk, input clr_n, input [7:0] d, output reg [7:0] q);
  always @(posedge clk or negedge clr_n)
    if (!clr_n) q <= 8'd0;
    else        q <= d;
endmodule

// 7485: 4-bit magnitude comparator with cascade inputs
module comp_7485 (input [3:0] a, input [3:0] b,
                  input igt, input ilt, input ieq,
                  output ogt, output olt, output oeq);
  assign ogt = (a > b) | ((a == b) & igt);
  assign olt = (a < b) | ((a == b) & ilt);
  assign oeq = (a == b) & ieq;
endmodule

// Two cascaded 7485 = 8-bit comparator
module comparator8 (input [7:0] a, input [7:0] b,
                    output gt, output lt, output eq);
  wire g0, l0, e0;
  comp_7485 lo (.a(a[3:0]), .b(b[3:0]), .igt(1'b0), .ilt(1'b0), .ieq(1'b1),
                .ogt(g0), .olt(l0), .oeq(e0));
  comp_7485 hi (.a(a[7:4]), .b(b[7:4]), .igt(g0), .ilt(l0), .ieq(e0),
                .ogt(gt), .olt(lt), .oeq(eq));
endmodule

// 74590-style 8-bit counter (simplified: output register not modelled)
module counter_74590 (input clk, input rst_n, input clr, input en,
                      output reg [7:0] q);
  always @(posedge clk or negedge rst_n)
    if (!rst_n)   q <= 8'd0;
    else if (clr) q <= 8'd0;
    else if (en)  q <= q + 8'd1;
endmodule

// ---------------- Adder / Subtractor ----------------
// SUB: a - b
// ADD: a - (~b) - 1 = a + b (mod 256), using the same subtractor
module add_sub (input [7:0] a, input [7:0] b, input is_add,
                output [7:0] result, output carry, output borrow);
  wire [7:0] b_in;
  wire bout;
  mux8 sel_b (.a(b), .b(~b), .sel(is_add), .y(b_in));
  subtractor8 u_sub (.a(a), .b(b_in), .bin(is_add), .diff(result), .bout(bout));
  assign carry  =  is_add & ~bout;
  assign borrow = ~is_add &  bout;
endmodule

// ---------------- Divider / Modulus (repeated subtraction) ----------------
module divider (input clk, input rst_n, input start,
                input [7:0] dividend, input [7:0] divisor,
                output [7:0] quotient, output [7:0] remainder,
                output reg done, output reg div_by_zero);
  reg running;
  wire [7:0] rem_q, dvs_q, diff, rem_next, rem_d, dvs_d;
  wire gt, lt, eq, bout;

  wire load = start & ~running;
  wire step = running & ~lt & (dvs_q != 8'd0);   // remainder >= divisor

  // Multiplexers choose: hold / subtract result / new operand
  mux8 m_step (.a(rem_q), .b(diff),     .sel(step), .y(rem_next));
  mux8 m_load (.a(rem_next), .b(dividend), .sel(load), .y(rem_d));
  mux8 m_dvs  (.a(dvs_q), .b(divisor),  .sel(load), .y(dvs_d));

  reg_74273 r_rem (.clk(clk), .clr_n(rst_n), .d(rem_d), .q(rem_q));
  reg_74273 r_dvs (.clk(clk), .clr_n(rst_n), .d(dvs_d), .q(dvs_q));

  comparator8 u_cmp (.a(rem_q), .b(dvs_q), .gt(gt), .lt(lt), .eq(eq));
  subtractor8 u_sub (.a(rem_q), .b(dvs_q), .bin(1'b0), .diff(diff), .bout(bout));

  // Counter is cleared on load and counts once per subtraction
  counter_74590 u_cnt (.clk(clk), .rst_n(rst_n), .clr(load), .en(step), .q(quotient));

  assign remainder = rem_q;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      running <= 1'b0;
      done <= 1'b0;
      div_by_zero <= 1'b0;
    end else begin
      done <= 1'b0;
      if (load) begin
        running <= 1'b1;
        div_by_zero <= (divisor == 8'd0);
      end else if (running && !step) begin
        running <= 1'b0;
        done <= 1'b1;
      end
    end
  end
endmodule

// ---------------- 8x8 combinational multiplier ----------------
module multiplier8x8 (input [7:0] a, input [7:0] b, output reg [15:0] product);
  integer i;
  always @(*) begin
    product = 16'd0;
    for (i = 0; i < 8; i = i + 1)
      if (b[i]) product = product + ({8'd0, a} << i);
  end
endmodule

// ---------------- Logarithm: y = floor(log2(x)) ----------------
module logarithmic_function (
  input x0, x1, x2, x3, x4, x5, x6, x7,
  output y1, y2, y3, y4);          // y1 = LSB
  wire w1, w2, w3, w4, w5, w6, w7, w8;
  wire q1, q2, q3, q4, q5, q6, q7;
  wire z1, z2, z3, z4, z5, z6, z7, z8;
  wire s1, s2, s3, s4, s5, s6, c1, c2, c3, c4, c5, c6;
  wire t1, t2, t3, t4, r1, r2;

  // STEP 1: 1's complement (XOR with 1)
  xor_gate xor_inst1 (.a(x0), .b(1'b1), .out1(w1));
  xor_gate xor_inst2 (.a(x1), .b(1'b1), .out1(w2));
  xor_gate xor_inst3 (.a(x2), .b(1'b1), .out1(w3));
  xor_gate xor_inst4 (.a(x3), .b(1'b1), .out1(w4));
  xor_gate xor_inst5 (.a(x4), .b(1'b1), .out1(w5));
  xor_gate xor_inst6 (.a(x5), .b(1'b1), .out1(w6));
  xor_gate xor_inst7 (.a(x6), .b(1'b1), .out1(w7));
  xor_gate xor_inst8 (.a(x7), .b(1'b1), .out1(w8));

  // STEP 2a: AND chain; q = 1 while no '1' has been seen from the MSB down
  and_gate and_inst1 (.a1(w8), .a2(1'b1), .out2(q7));
  and_gate and_inst2 (.a1(w7), .a2(q7), .out2(q6));
  and_gate and_inst3 (.a1(w6), .a2(q6), .out2(q5));
  and_gate and_inst4 (.a1(w5), .a2(q5), .out2(q4));
  and_gate and_inst5 (.a1(w4), .a2(q4), .out2(q3));
  and_gate and_inst6 (.a1(w3), .a2(q3), .out2(q2));
  and_gate and_inst7 (.a1(w2), .a2(q2), .out2(q1));

  // STEP 2b: XNOR with 0 inverts q, giving a thermometer code
  xnor_gate xnor_inst1 (.i1(q7), .i2(1'b0), .out3(z8));
  xnor_gate xnor_inst2 (.i1(q6), .i2(1'b0), .out3(z7));
  xnor_gate xnor_inst3 (.i1(q5), .i2(1'b0), .out3(z6));
  xnor_gate xnor_inst4 (.i1(q4), .i2(1'b0), .out3(z5));
  xnor_gate xnor_inst5 (.i1(q3), .i2(1'b0), .out3(z4));
  xnor_gate xnor_inst6 (.i1(q2), .i2(1'b0), .out3(z3));
  xnor_gate xnor_inst7 (.i1(q1), .i2(1'b0), .out3(z2));
  assign z1 = 1'b0;               // bit 0 does not add to log2

  // STEP 3: count the ones - four 1-bit adders
  half_adder h_adder1 (.inp1(z8), .inp2(z7), .s(s4), .c(c4));
  half_adder h_adder2 (.inp1(z6), .inp2(z5), .s(s3), .c(c3));
  half_adder h_adder3 (.inp1(z4), .inp2(z3), .s(s2), .c(c2));
  half_adder h_adder4 (.inp1(z2), .inp2(z1), .s(s1), .c(c1));

  // STEP 4: two 2-bit adders
  half_adder h_adder5 (.inp1(s3), .inp2(s4), .s(r1), .c(t1));
  full_adder f_adder2 (.in1(c3), .in2(c4), .cin(t1), .sum(s5), .carry(c5));
  half_adder h_adder6 (.inp1(s1), .inp2(s2), .s(r2), .c(t2));
  full_adder f_adder4 (.in1(c1), .in2(c2), .cin(t2), .sum(s6), .carry(c6));

  // STEP 5: final adder
  half_adder h_adder7 (.inp1(r1), .inp2(r2), .s(y1), .c(t3));
  full_adder f_adder8 (.in1(s5), .in2(s6), .cin(t3), .sum(y2), .carry(t4));
  full_adder f_adder9 (.in1(c5), .in2(c6), .cin(t4), .sum(y3), .carry(y4));
endmodule

// ---------------- Top-level ALU ----------------
// Keep op, a and b stable from 'start' until 'done'.
module alu8 (input clk, input rst_n, input start,
             input [2:0] op, input [7:0] a, input [7:0] b,
             output reg [15:0] result, output done,
             output carry, output borrow, output error);
  localparam ADD = 3'b000, SUB = 3'b001, MUL = 3'b010,
             DIV = 3'b011, MOD = 3'b100, LOG = 3'b101;

  wire [7:0] as_result, quotient, remainder;
  wire [15:0] product;
  wire [3:0] log_y;
  wire as_carry, as_borrow, div_done, dbz;
  wire is_div = (op == DIV) || (op == MOD);
  reg comb_done;

  add_sub u_addsub (.a(a), .b(b), .is_add(op == ADD),
                    .result(as_result), .carry(as_carry), .borrow(as_borrow));
  multiplier8x8 u_mul (.a(a), .b(b), .product(product));
  divider u_div (.clk(clk), .rst_n(rst_n), .start(start & is_div),
                 .dividend(a), .divisor(b),
                 .quotient(quotient), .remainder(remainder),
                 .done(div_done), .div_by_zero(dbz));
  logarithmic_function u_log (
    .x0(a[0]), .x1(a[1]), .x2(a[2]), .x3(a[3]),
    .x4(a[4]), .x5(a[5]), .x6(a[6]), .x7(a[7]),
    .y1(log_y[0]), .y2(log_y[1]), .y3(log_y[2]), .y4(log_y[3]));

  always @(posedge clk or negedge rst_n)
    if (!rst_n) comb_done <= 1'b0;
    else        comb_done <= start & ~is_div;

  always @(*) begin
    case (op)
      ADD, SUB: result = {8'd0, as_result};
      MUL:      result = product;
      DIV:      result = dbz ? 16'd0 : {8'd0, quotient};
      MOD:      result = dbz ? 16'd0 : {8'd0, remainder};
      LOG:      result = {12'd0, log_y};
      default:  result = 16'd0;
    endcase
  end

  assign done   = is_div ? div_done : comb_done;
  assign carry  = (op == ADD) & as_carry;
  assign borrow = (op == SUB) & as_borrow;
  assign error  = (is_div & dbz) | ((op == LOG) & (a == 8'd0));
endmodule
