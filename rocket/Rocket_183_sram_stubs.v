// SRAM macros referenced by the generated RTL, kept as black boxes for synthesis
(* blackbox *)
module ram_16x63(
  input [3:0] R0_addr,
  input [0:0] R0_en,
  input [0:0] R0_clk,
  output [62:0] R0_data,
  input [3:0] W0_addr,
  input [0:0] W0_en,
  input [0:0] W0_clk,
  input [62:0] W0_data
);
endmodule

(* blackbox *)
module split_cc_dir_ext_10_17(
  input [9:0] RW0_addr,
  input [0:0] RW0_clk,
  input [16:0] RW0_wdata,
  output [16:0] RW0_rdata,
  input [0:0] RW0_en,
  input [0:0] RW0_wmode,
  input [1:0] RW0_wmask
);
endmodule

(* blackbox *)
module split_cc_banks_0_ext_14_64(
  input [13:0] RW0_addr,
  input [0:0] RW0_clk,
  input [63:0] RW0_wdata,
  output [63:0] RW0_rdata,
  input [0:0] RW0_en,
  input [0:0] RW0_wmode
);
endmodule

(* blackbox *)
module split_tag_array_ext_6_22(
  input [5:0] RW0_addr,
  input [0:0] RW0_clk,
  input [21:0] RW0_wdata,
  output [21:0] RW0_rdata,
  input [0:0] RW0_en,
  input [0:0] RW0_wmode,
  input [1:0] RW0_wmask
);
endmodule

(* blackbox *)
module split_array_0_0_0_ext_9_64_2port(
  input [8:0] R0_addr,
  input [0:0] R0_clk,
  output [63:0] R0_data,
  input [0:0] R0_en,
  input [8:0] W0_addr,
  input [0:0] W0_clk,
  input [63:0] W0_data,
  input [0:0] W0_en
);
endmodule

(* blackbox *)
module split_rockettile_icache_tag_array_ext_6_21(
  input [5:0] RW0_addr,
  input [0:0] RW0_clk,
  input [20:0] RW0_wdata,
  output [20:0] RW0_rdata,
  input [0:0] RW0_en,
  input [0:0] RW0_wmode,
  input [1:0] RW0_wmask
);
endmodule

(* blackbox *)
module split_rockettile_icache_data_arrays_0_ext_9_32(
  input [8:0] RW0_addr,
  input [0:0] RW0_clk,
  input [31:0] RW0_wdata,
  output [31:0] RW0_rdata,
  input [0:0] RW0_en,
  input [0:0] RW0_wmode,
  input [3:0] RW0_wmask
);
endmodule

(* blackbox *)
module split_mem_ext_13_8(
  input [12:0] RW0_addr,
  input [0:0] RW0_clk,
  input [7:0] RW0_wdata,
  output [7:0] RW0_rdata,
  input [0:0] RW0_en,
  input [0:0] RW0_wmode,
  input [0:0] RW0_wmask
);
endmodule
