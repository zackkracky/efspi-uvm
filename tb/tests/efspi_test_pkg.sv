// efspi_test_pkg: every test, selected with +UVM_TESTNAME
package efspi_test_pkg;
  import uvm_pkg::*;
  import spi_agent_pkg::*;
  import efspi_env_pkg::*;
  import efspi_seq_pkg::*;
  `include "uvm_macros.svh"

  `include "hello_test.sv"
  `include "efspi_base_test.sv"
  `include "known_bug_catcher.sv"
  `include "reg_base_test.sv"
  `include "reg_reset_test.sv"
  `include "reg_bit_bash_test.sv"
  `include "efspi_vseq_test.sv"
  `include "smoke_test.sv"
  `include "random_test.sv"
  `include "fifo_test.sv"
  `include "irq_test.sv"
  `include "ctrl_test.sv"
  `include "addr_test.sv"
  `include "reset_test.sv"
  `include "bug_base_test.sv"
  `include "bug05_test.sv"
  `include "bug06_test.sv"
  `include "bug08_test.sv"
endpackage
