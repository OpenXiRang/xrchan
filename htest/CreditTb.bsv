package CreditTb;

import StmtFSM::*;
import ChanAbi::*;
import CreditChan::*;

(* synthesize *)
module mkCreditTb(Empty);
  CreditLink#(Bit#(16), 2) cl <- mkCreditLink(2);

  Stmt test = seq
    action
      if (cl.credits(0) != 2) begin $display("FAIL init vc0"); $finish(1); end
    endaction
    action
      if (cl.credits(1) != 2) begin $display("FAIL init vc1"); $finish(1); end
      sendFlit(cl, 1'b0, 16'hBEEF);
    endaction
    action
      if (cl.credits(0) != 1 || !cl.notEmpty(0) || cl.first(0) != 16'hBEEF) begin
        $display("FAIL vc0 send"); $finish(1);
      end
      sendFlit(cl, 1'b1, 16'hCAFE);
      cl.deq(0);
    endaction
    action
      retCred(cl, 1'b0);
    endaction
    action
      if (cl.credits(0) != 2 || !cl.notEmpty(1) || cl.first(1) != 16'hCAFE) begin
        $display("FAIL vc1 / vc0 return"); $finish(1);
      end
      cl.deq(1);
    endaction
    action
      retCred(cl, 1'b1);
    endaction
    action
      if (cl.credits(1) != 2 || cl.notEmpty(0)) begin
        $display("FAIL final cred"); $finish(1);
      end
      $display("PASS CreditTb: CreditChan per-VC flit + credit roundtrip passed");
      $finish(0);
    endaction
  endseq;

  FSM fsm <- mkFSM(test);
  Reg#(Bool) started <- mkReg(False);
  rule start (!started);
    started <= True;
    fsm.start;
  endrule
endmodule

endpackage
