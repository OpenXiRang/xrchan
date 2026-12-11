package FairTb;

import XrchanCfg::*;

import Vector::*;
import RegIf::*;
import Waist::*;
import Fakes::*;

// 只问一件事：一个一刻不停的发起方会不会把另一个饿死。
//
// 判据是「排在后面那个跑得完」，不是「跑得快」。固定优先级下前面那个永远有请求，
// 后面那个一次也轮不到——表现是跑不完而不是跑得慢，所以超时也是判据的一部分。
(* synthesize *)
module mkFairTb(Empty);
  RegIf#(AW, DW)     f <- mkFast;
  RegTarget#(AW, DW) s <- mkSlow(4);

  RegTarget#(AW, DW) ft <- asTarget(f);
  Vector#(2, Bit#(AW)) bases = cons('h00, cons('h20, nil));
  Vector#(2, Bit#(AW)) spans = cons('h10, cons('h10, nil));
  Vector#(2, RegTarget#(AW, DW)) ts = cons(ft, cons(s, nil));
  RegTarget#(AW, DW) fab <- mkRegDemux(bases, spans, ts);

  // 前面这个一刻不停，而且到超时也跑不完——它得一直占着，才谈得上饿死后面的。
  // 圈数给少了它自己先收工，后面那个于是照样跑得完，判据就白设了
  FakeMgr hog <- mkProg('h04, 'hD4D4D4D4, 3000, 0);
  FakeMgr lil <- mkProg('h24, 'hE5E5E5E5, 4,    0);

  Vector#(2, RegManager#(AW, DW)) ms = cons(hog.m, cons(lil.m, nil));
  Empty arb <- mkArb(ms, fab);

  Reg#(Bit#(16)) cyc <- mkReg(0);

  rule timeout;
    cyc <= cyc + 1;
    if (cyc > 4000) begin
      $display("TIMEOUT the second initiator never got the bus");
      $finish(1);
    end
  endrule

  rule fini (lil.fin);
    if (lil.bad) $display("FAIL the starved initiator read back the wrong data");
    else $display("PASS fair: a back to back initiator does not starve the other one");
    $finish(lil.bad ? 1 : 0);
  endrule
endmodule

endpackage
