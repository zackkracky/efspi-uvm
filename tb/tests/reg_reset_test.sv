// reg_reset_test: reset value of every register that has a defined one (VPLAN REG-01)
class reg_reset_test extends reg_base_test;
  `uvm_component_utils(reg_reset_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task body();
    uvm_reg_hw_reset_seq seq = uvm_reg_hw_reset_seq::type_id::create("seq");
    check_volatile("after reset");                        // first, before anything can move the FIFOs
    seq.model = env.ral;
    seq.start(null);
  endtask
endclass
