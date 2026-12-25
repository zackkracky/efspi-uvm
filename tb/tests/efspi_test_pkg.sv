// efspi_test_pkg: every test, selected with +UVM_TESTNAME
package efspi_test_pkg;
  import uvm_pkg::*;
  import efspi_env_pkg::*;
  `include "uvm_macros.svh"

  `include "hello_test.sv"
  `include "efspi_base_test.sv"
  `include "reg_base_test.sv"
  `include "reg_reset_test.sv"
  `include "reg_bit_bash_test.sv"
endpackage
