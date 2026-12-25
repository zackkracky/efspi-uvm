// bug_base_test: a test that passes only while the scoreboard still reports one documented DUT bug
//
// The errors named in `ids` are expected and counted, any other error fails the test as usual. If a new
// DUT version fixes the bug, the test fails and docs/BUG_LOG.md has to be updated.
class bug_base_test extends efspi_base_test;
  `uvm_component_utils(bug_base_test)

  known_bug_catcher catcher;
  string            required;                             // the ID that has to appear

  function new(string name, uvm_component parent);
    super.new(name, parent);
    catcher = known_bug_catcher::type_id::create("catcher");
  endfunction

  virtual function void start_of_simulation_phase(uvm_phase phase);
    uvm_report_cb::add(null, catcher);
  endfunction

  virtual function void report_phase(uvm_phase phase);
    if (catcher.hits.exists(required))
      `uvm_info("KNOWNBUG", $sformatf("%s reported %0d times, as documented",
                                      required, catcher.hits[required]), UVM_LOW)
    else `uvm_error("BUGGONE", {"no ", required, " error: the documented bug did not show"})
  endfunction
endclass
