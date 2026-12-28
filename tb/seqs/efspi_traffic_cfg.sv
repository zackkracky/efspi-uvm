// efspi_traffic_cfg: random controller set-up for one round of traffic
class efspi_traffic_cfg extends uvm_object;
  rand bit [1:0]    mode;                                 // {cpha, cpol}
  rand bit [7:0]    pr;
  rand bit          rx_en;
  rand bit [3:0]    tx_thr, rx_thr;
  rand bit [5:0]    im;
  rand int unsigned n_ops;

  constraint c_pr    {pr >= 2;}                           // README, PR row
  constraint c_bug05 {rx_en -> pr >= 4;}                  // received data is wrong at 2 and 3, bug05_test
  constraint c_speed {pr dist {[2 : 3] :/ 10, [4 : 15] :/ 70, [16 : 127] :/ 15, [128 : 255] :/ 5};}
  constraint c_rx    {rx_en dist {1 := 4, 0 := 1};}
  constraint c_ops   {n_ops inside {[10 : 60]}; pr > 32 -> n_ops <= 20;}  // slow bytes: fewer of them

  `uvm_object_utils(efspi_traffic_cfg)

  function new(string name = "efspi_traffic_cfg");
    super.new(name);
  endfunction

  virtual function string convert2string();
    return $sformatf("mode %0d, PR %0d, rx_en %0d, thresholds TX %0d RX %0d, IM 0x%02h, %0d operations",
                     {mode[0], mode[1]}, pr, rx_en, tx_thr, rx_thr, im, n_ops);
  endfunction
endclass
