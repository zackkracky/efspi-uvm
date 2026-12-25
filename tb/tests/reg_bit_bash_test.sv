// reg_bit_bash_test: access policy of every field (VPLAN REG-02)
class reg_bit_bash_test extends reg_base_test;
  `uvm_component_utils(reg_bit_bash_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task body();
    uvm_reg_bit_bash_seq seq = uvm_reg_bit_bash_seq::type_id::create("seq");
    uvm_reg              regs[$];
    uvm_reg_field        fields[$];
    uvm_status_e         status;
    env.ral.get_registers(regs);
    foreach (regs[i]) begin
      fields.delete();
      regs[i].get_fields(fields);
      if (fields[0].get_access() != "RW")                 // read-only: below; write-only: no read data, SI-06
        uvm_resource_db#(bit)::set({"REG::", regs[i].get_full_name()}, "NO_REG_BIT_BASH_TEST", 1'b1, this);
    end
    seq.model = env.ral;
    seq.start(null);
    env.ral.IC.write(status, 'h3F);                       // bashing the TX threshold set TXB, sticky (SI-04)
    write_all(32'hFFFF_FFFF);                             // SI-01: mode "w" in the table, but status reads
    check_volatile("after writing ones");
    write_all(32'h0);
    check_volatile("after writing zeros");
  endtask

  virtual task write_all(bit [31:0] data);
    uvm_status_e status;
    foreach (volatile_regs[i]) begin
      volatile_regs[i].write(status, 64'(data));
      if (status != UVM_IS_OK) `uvm_error("REGACC", {"write to ", volatile_regs[i].get_name(), " failed"})
    end
  endtask
endclass
