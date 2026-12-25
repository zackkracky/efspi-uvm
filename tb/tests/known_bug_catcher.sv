// known_bug_catcher: turns the errors one documented DUT bug causes into counted infos
class known_bug_catcher extends uvm_report_catcher;
  `uvm_object_utils(known_bug_catcher)

  string       ids[$];                                    // message IDs the bug is known to raise
  int unsigned hits[string];

  function new(string name = "known_bug_catcher");
    super.new(name);
  endfunction

  virtual function action_e catch();
    if (get_severity() == UVM_ERROR && get_id() inside {ids}) begin
      hits[get_id()]++;
      set_severity(UVM_INFO);
    end
    return THROW;
  endfunction
endclass
