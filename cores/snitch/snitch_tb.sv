// Self-contained Snitch smoke test: no binary loader or native testbench.
module snitch_tb;
  timeunit 1ns;
  timeprecision 1ps;

  logic clk = 0;
  logic rst = 1;
  initial forever begin
    #5ns clk = 1;
    #5ns clk = 0;
  end
  // Release reset away from a clock edge.
  initial #22ns rst = 0;

  logic [31:0] inst_addr, inst_data;
  logic [31:0] data_addr;
  logic data_write, data_valid;
  logic [3:0] data_amo;
  logic [63:0] data_wdata;
  logic [7:0] data_strb;
  logic response_valid = 0;
  logic response_ready;
  logic [63:0] response_data = 0;

  localparam logic [31:0] TohostAddr = 32'h6000_0000;
  localparam logic [31:0] FromhostAddr = 32'h6000_0040;
  localparam logic [31:0] OutputAddr = 32'h6000_0080;
  localparam int unsigned OutputBytes = 64;

  logic [63:0] tohost = 0;
  logic [63:0] fromhost = 0;
  logic [8*OutputBytes-1:0] output_buffer = 0;
  logic output_access;
  logic [63:0] read_data, write_mask, command;

  always_comb begin
    output_access = data_addr >= OutputAddr && data_addr < OutputAddr + OutputBytes;
    read_data = 0;
    if (data_addr == TohostAddr)
      read_data = tohost;
    else if (data_addr == FromhostAddr)
      read_data = fromhost;
    else if (output_access)
      read_data = output_buffer[(data_addr - OutputAddr)*8 +: 64];

    for (int i = 0; i < 8; i++)
      write_mask[i*8 +: 8] = {8{data_strb[i]}};
    command = (tohost & ~write_mask) | (data_wdata & write_mask);
  end
  wire data_ready = !response_valid;

  // Serialize requests and acknowledge each one on the next cycle. This
  // snapshot's LSU tracks stores in its outstanding-request queue as well.
  always_ff @(posedge clk) begin
    if (rst) begin
      response_valid <= 0;
      response_data <= 0;
    end else if (response_valid && response_ready) begin
      response_valid <= 0;
    end else if (data_valid && data_ready) begin
      response_valid <= 1;
      response_data <= read_data;
    end
  end

  // Constant instruction memory, starting at the core's reset vector.
  // t0 = tohost; t1 = little-endian "hi\n", then write/exit commands.
  // Only the host buffer/mailboxes are writable; there is no RAM or ELF.
  always_comb begin
    case (inst_addr)
      32'h0001_0000: inst_data = 32'h6000_02b7; // lui  t0, 0x60000
      32'h0001_0004: inst_data = 32'h000a_7337; // lui  t1, 0xa7
      32'h0001_0008: inst_data = 32'h9683_0313; // addi t1, t1, -1688 (0xa6968)
      32'h0001_000c: inst_data = 32'h0862_a023; // sw   t1, 128(t0) (output buffer)
      32'h0001_0010: inst_data = 32'h0400_0313; // addi t1, zero, 64 (SYS_write)
      32'h0001_0014: inst_data = 32'h0062_a023; // sw   t1, 0(t0)   (tohost)
      32'h0001_0018: inst_data = 32'h0010_0313; // addi t1, zero, 1  (success)
      32'h0001_001c: inst_data = 32'h0062_a023; // sw   t1, 0(t0)   (tohost)
      default:       inst_data = 32'h0000_006f; // jal  zero, 0     (park)
    endcase
  end

  snitch #(.BootAddr(32'h0001_0000)) dut (
    .clk_i(clk),
    .rst_i(rst),
    .hart_id_i(32'd0),
    .inst_addr_o(inst_addr),
    .inst_data_i(inst_data),
    .inst_valid_o(),
    .inst_ready_i(1'b1),
    .acc_qaddr_o(),
    .acc_qid_o(),
    .acc_qdata_op_o(),
    .acc_qdata_arga_o(),
    .acc_qdata_argb_o(),
    .acc_qdata_argc_o(),
    .acc_qvalid_o(),
    .acc_qready_i(1'b0),
    .acc_pdata_i(64'd0),
    .acc_pid_i(5'd0),
    .acc_perror_i(1'b0),
    .acc_pvalid_i(1'b0),
    .acc_pready_o(),
    .data_qaddr_o(data_addr),
    .data_qwrite_o(data_write),
    .data_qamo_o(data_amo),
    .data_qdata_o(data_wdata),
    .data_qstrb_o(data_strb),
    .data_qvalid_o(data_valid),
    .data_qready_i(data_ready),
    .data_pdata_i(response_data),
    .data_perror_i(1'b0),
    .data_pvalid_i(response_valid),
    .data_pready_o(response_ready),
    .wake_up_sync_i(1'b0),
    .fpu_rnd_mode_o(),
    .fpu_status_i('0),
    .core_events_o()
  );

  int unsigned cycles = 0;

  always_ff @(posedge clk) begin
    if (rst) begin
      tohost <= 0;
      fromhost <= 0;
      output_buffer <= 0;
      cycles <= 0;
    end else begin
      cycles <= cycles + 1;
      if (data_valid && data_ready && data_write && data_amo == 0) begin
        if (output_access) begin
          for (int i = 0; i < 8; i++)
            if (data_strb[i])
              output_buffer[(data_addr - OutputAddr + i)*8 +: 8] <= data_wdata[i*8 +: 8];
        end else if (data_addr == FromhostAddr) begin
          fromhost <= (fromhost & ~write_mask) | (data_wdata & write_mask);
        end else if (data_addr == TohostAddr) begin
          tohost <= command;
          if (data_strb[0] && command == 64)
            fromhost <= 1;
        end
      end
    end
  end

  // Host mailbox protocol, independent of the program's store sequence.
  // Writes update only enabled byte lanes. A tohost write containing byte zero
  // commits a command; high bytes can be populated first for a wider value.
  always @(posedge clk) begin
    if (!rst) begin
      if (cycles == 255)
        $fatal(1, "Snitch timed out before successful tohost termination");
      if (data_valid && data_ready) begin
        if (data_amo != 0)
          $fatal(1, "Atomic memory requests are not supported");
        if (data_addr[2:0] != 0 ||
            !(output_access || data_addr == TohostAddr || data_addr == FromhostAddr))
          $fatal(1, "Unmapped or unaligned data access: %h", data_addr);
        if (data_write && data_addr == TohostAddr && data_strb[0]) begin
          if (command[0]) begin
            if (command[63:1] != 0)
              $fatal(1, "Binary exited with code %0d", command[63:1]);
            $display("Binary exited successfully");
            $finish;
          end else if (command == 64) begin
            // Print a bounded, NUL-terminated byte string, without adding a
            // newline. Newlines, if wanted, are part of the guest's output.
            for (int i = 0; i < OutputBytes; i++) begin
              if (output_buffer[i*8 +: 8] == 0)
                break;
              $write("%c", output_buffer[i*8 +: 8]);
            end
          end else if (command != 0) begin
            $fatal(1, "Unsupported tohost command: %h", command);
          end
        end
      end
    end
  end
endmodule
