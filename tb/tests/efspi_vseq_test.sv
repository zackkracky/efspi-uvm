// efspi_vseq_test: runs one virtual sequence; the tests below only choose which
class efspi_vseq_test #(type VSEQ = efspi_smoke_vseq) extends efspi_base_test;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task body();
    VSEQ vseq = VSEQ::type_id::create("vseq");
    vseq.start(env.vsqr);
  endtask
endclass
