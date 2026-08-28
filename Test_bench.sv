`timescale 1ns/1ps
`include "uvm_macros.svh"
import uvm_pkg::*;

////////////////////////////////////////////////
class transaction extends uvm_sequence_item;
  rand bit [3:0] a;
  rand bit [3:0] b;
 		bit [4:0] y;
  
  function new(input string path="transaction");
    super.new(path);
  endfunction
  
  `uvm_object_utils_begin(transaction)
  `uvm_field_int(a, UVM_DEFAULT)
  `uvm_field_int(b, UVM_DEFAULT)
  `uvm_field_int(y, UVM_DEFAULT)
  `uvm_object_utils_end
  
endclass 

///////////////////////////////////////////////////

class sequence1 extends uvm_sequence#(transaction);
  `uvm_object_utils(sequence1)
  
  transaction t;
  integer i;
  
  function new(input string path = "sequence1");
    super.new(path);
  endfunction
  
  virtual task body();
    t=transaction::type_id::create("t");
    repeat(10)
      begin 
        start_item(t);
        t.randomize();
        `uvm_info("seq1",$sformatf("data send to driver a= %0d, b=%0d", t.a, t.b),UVM_NONE);
        finish_item(t);
      end
  endtask
  
endclass

///////////////////////////////////////////////////////

class driver extends uvm_driver#(transaction);
  `uvm_component_utils(driver)
  
  transaction t;
  virtual add_if aif;
  function new(input string path="driver", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    t=transaction::type_id::create("t");
    if(!uvm_config_db #(virtual add_if)::get(this,"","aif",aif))
      `uvm_error("DRV","unable to access uvm_config_db");
  endfunction
  
  virtual task run_phase(uvm_phase phase);
    forever
      begin
        seq_item_port.get_next_item(t);
        aif.a <= t.a;
        aif.b <= t.b;
        `uvm_info("DRV",$sformatf("trigger DUT a:%d, b=%d",t.a,t.b),UVM_NONE);
        #10;   // hold the transaction stable for a full monitor sample window —
               // without this the driver outran the monitor and most
               // transactions were overwritten before ever being observed
        seq_item_port.item_done();
      end
  endtask
  
endclass

////////////////////////////////////////////////////////

class monitor extends uvm_monitor;
  `uvm_component_utils(monitor)
  
  uvm_analysis_port #(transaction) send;
  
    transaction t;
  virtual add_if aif;
  
  function new(input string path = "monitor", uvm_component parent = null);
    super.new(path,parent);
    send = new ("send", this);
  endfunction
  
    virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    t=transaction::type_id::create("t");
    if(!uvm_config_db #(virtual add_if)::get(this,"","aif",aif))
      `uvm_error("MON","unable to access uvm_config_db");
  endfunction
  
  virtual task run_phase(uvm_phase phase);
    forever begin 
     #10;
      t.a = aif.a;
      t.b = aif.b;
      t.y = aif.y; 
      `uvm_info("MON", $sformatf("Data send to Scoreboard a := %0d, b :=%0d, c =:%d",aif.a, aif.b, aif.y), UVM_NONE);
      send.write(t);
    end
    
  endtask
endclass

////////////////////////////////////////////////////////////////////////////

class scoreboard extends uvm_scoreboard;
  `uvm_component_utils(scoreboard)
  
  uvm_analysis_imp#(transaction, scoreboard)recv;
  
  transaction tr;
  
  function new (input string path = "scoreboard", uvm_component parent);
    super.new(path, parent);
    recv = new("recv", this);
  endfunction
  
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    tr= transaction::type_id::create("tr");
  endfunction
  
  virtual function void write(input transaction t);
    tr=t;
    `uvm_info("SCO", $sformatf("Data recived from monitor a:%0d, b : %d, c:%d",tr.a,tr.b,tr.y), UVM_NONE);
    
    if(tr.y == tr.a+tr.b)
      `uvm_info("SCO", "TEST Passed", UVM_NONE)
    else 
      `uvm_info("SCO", "test Failed", UVM_NONE);
  endfunction 
    
endclass
/////////////////////////////////////////////////////////////////////////////

class agent extends uvm_agent;
  `uvm_component_utils(agent)
  
  
  function new(input string path = "agent", uvm_component parent = null);
    super.new(path, parent);
  endfunction
  
  
  monitor m;
  driver d;
  
  uvm_sequencer#(transaction) seqr;
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    m = monitor::type_id::create("m", this);
    d = driver::type_id::create("d", this );
    seqr = uvm_sequencer#(transaction)::type_id::create("seqr", this);
  endfunction
  
  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    d.seq_item_port.connect(seqr.seq_item_export);
    
  endfunction
endclass

/////////////////////////////////////////////////////////////////////////////

class env extends uvm_env;
`uvm_component_utils(env)
 
 
  function new(input string inst = "ENV", uvm_component c=null);
super.new(inst, c);
endfunction
 
scoreboard s;
agent a;
 
virtual function void build_phase(uvm_phase phase);
super.build_phase(phase);
  s = scoreboard::type_id::create("s",this);
  a = agent::type_id::create("a",this);
endfunction
 
 
virtual function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
a.m.send.connect(s.recv);
endfunction
 
endclass
 
////////////////////////////////////////////
 
class test extends uvm_test;
`uvm_component_utils(test)
 
 
function new(input string inst = "TEST", uvm_component c);
super.new(inst, c);
endfunction
 
sequence1 gen;
env e;
 
virtual function void build_phase(uvm_phase phase);
super.build_phase(phase);
  gen = sequence1::type_id::create("gen");
  e = env::type_id::create("e",this);
endfunction
 
virtual task run_phase(uvm_phase phase);
   phase.raise_objection(this);
   gen.start(e.a.seqr);   // blocks until all 10 items are driven (now ~100ns
                          // with the driver's #10 pacing), so only a small
                          // margin is needed here for the final monitor
                          // sample to settle — not another full sequence's
                          // worth of time (a prior #110 here re-sampled the
                          // stale last transaction 11 extra times)
   #15;
   phase.drop_objection(this);
endtask
endclass
//////////////////////////////////////
 
module add_tb();

  add_if aif();
  adder dut(.a(aif.a), .b(aif.b), .y(aif.y));

  initial 
    begin 
      $dumpfile("dump.vcd");
      $dumpvars;
    end 

  initial 
    begin 
      uvm_config_db#(virtual add_if):: set(null,"uvm_test_top.e.a*", "aif", aif);
      run_test("test");
    end
endmodule 
