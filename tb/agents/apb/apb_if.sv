// apb_if: APB3 signals and the interrupt line, with clocking blocks and protocol assertions
`default_nettype none

/* verilator lint_off UNUSEDSIGNAL */                      // docs/TOOL_GAPS.md row 6
/* verilator lint_off UNDRIVEN */
interface apb_if (
  input wire logic pclk,
  input wire logic presetn
);
  logic        psel;
  logic        penable;
  logic        pwrite;
  logic [31:0] paddr;
  logic [31:0] pwdata;
  logic [31:0] prdata;
  logic        pready;
  logic        irq;
  int unsigned cycle;                                     // PCLK edges so far: time stamp for transactions
  logic        reset_req;                                 // asks tb_top for another reset

  initial begin
    cycle     = 0;
    reset_req = 1'b0;
  end
  always @(posedge pclk) cycle <= cycle + 1;

  clocking drv_cb @(posedge pclk);
    default input #1step output #1;
    output psel, penable, pwrite, paddr, pwdata;
    input  prdata, pready;
  endclocking

  clocking mon_cb @(posedge pclk);
    default input #1step;
    input psel, penable, pwrite, paddr, pwdata, prdata, pready, irq, cycle;
  endclocking

  modport drv (clocking drv_cb, input presetn);
  modport mon (clocking mon_cb, input presetn);

  task automatic reset();                                 // returns when the reset is over
    reset_req = 1'b1;
    @(negedge presetn);
    reset_req = 1'b0;
    @(posedge presetn);
  endtask

  // IHI 0024, transfer rules
  property p_setup_then_access;
    @(posedge pclk) disable iff (!presetn) psel && !penable |=> psel && penable;
  endproperty
  property p_stable_in_access;
    @(posedge pclk) disable iff (!presetn)
      psel && !penable |=> $stable(paddr) && $stable(pwrite) && $stable(pwdata);
  endproperty
  property p_access_ends;
    @(posedge pclk) disable iff (!presetn) psel && penable && pready |=> !penable;
  endproperty
  property p_enable_needs_select;
    @(posedge pclk) disable iff (!presetn) penable |-> psel;
  endproperty

  a_p01_setup_then_access:   assert property (p_setup_then_access)   else $error("p01 setup without access");
  a_p02_stable_in_access:    assert property (p_stable_in_access)    else $error("p02 address phase changed");
  a_p03_access_ends:         assert property (p_access_ends)         else $error("p03 PENABLE held after PREADY");
  a_p04_enable_needs_select: assert property (p_enable_needs_select) else $error("p04 PENABLE without PSEL");
endinterface
/* verilator lint_on UNDRIVEN */
/* verilator lint_on UNUSEDSIGNAL */

`default_nettype wire
