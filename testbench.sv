// Self-checking testbench for alu8
`timescale 1ns/1ps

module alu8_tb;
  reg clk = 0, rst_n = 0, start = 0;
  reg [2:0] op = 0;
  reg [7:0] a = 0, b = 0;
  wire [15:0] result;
  wire done, carry, borrow, error;

  integer tests = 0, fails = 0, i, k;

  alu8 dut (.clk(clk), .rst_n(rst_n), .start(start), .op(op), .a(a), .b(b),
            .result(result), .done(done), .carry(carry), .borrow(borrow),
            .error(error));

  always #5 clk = ~clk;

  function [15:0] expected(input [2:0] f, input [7:0] x, input [7:0] y);
    integer n;
    begin
      case (f)
        3'd0: expected = (x + y) & 16'h00FF;
        3'd1: expected = (x - y) & 16'h00FF;
        3'd2: expected = x * y;
        3'd3: expected = (y == 0) ? 0 : x / y;
        3'd4: expected = (y == 0) ? 0 : x % y;
        3'd5: begin
          expected = 0;
          for (n = 1; n < 8; n = n + 1) if (x[n]) expected = n;
        end
        default: expected = 0;
      endcase
    end
  endfunction

  task run(input [2:0] f, input [7:0] x, input [7:0] y, input show);
    reg exp_c, exp_b, exp_e;
    begin
      @(negedge clk); op = f; a = x; b = y; start = 1;
      @(negedge clk); start = 0;
      while (!done) @(negedge clk);
      exp_c = (f == 0) && (x + y > 255);
      exp_b = (f == 1) && (x < y);
      exp_e = ((f == 3 || f == 4) && y == 0) || (f == 5 && x == 0);
      tests = tests + 1;
      if (result !== expected(f, x, y) || carry !== exp_c ||
          borrow !== exp_b || error !== exp_e) begin
        fails = fails + 1;
        $display("FAIL op=%0d a=%0d b=%0d got=%0d exp=%0d", f, x, y,
                 result, expected(f, x, y));
      end else if (show)
        $display("PASS %s a=%0d b=%0d -> result=%0d carry=%b borrow=%b error=%b",
                 name(f), x, y, result, carry, borrow, error);
      @(negedge clk);
    end
  endtask

  function [23:0] name(input [2:0] f);
    case (f)
      3'd0: name = "ADD"; 3'd1: name = "SUB"; 3'd2: name = "MUL";
      3'd3: name = "DIV"; 3'd4: name = "MOD"; 3'd5: name = "LOG";
      default: name = "???";
    endcase
  endfunction

  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, alu8_tb);

    repeat (2) @(negedge clk);
    rst_n = 1;

    // demo cases
    run(0, 25, 17, 1);
    run(0, 200, 100, 1);
    run(1, 90, 35, 1);
    run(1, 20, 50, 1);
    run(2, 12, 11, 1);
    run(2, 255, 255, 1);
    run(3, 29, 4, 1);
    run(4, 29, 4, 1);
    run(3, 7, 0, 1);
    run(5, 1, 0, 1);
    run(5, 8, 0, 1);
    run(5, 255, 0, 1);

    $dumpoff;
    for (i = 0; i < 256; i = i + 1) run(5, i, 0, 0);      
    run(3, 255, 1, 0);  run(4, 255, 255, 0);  run(3, 0, 9, 0);
    for (k = 0; k < 6; k = k + 1)
      for (i = 0; i < 300; i = i + 1) run(k, $urandom, $urandom, 0);

    $display("\n%0d tests run, %0d failed", tests, fails);
    $finish;
  end
endmodule
