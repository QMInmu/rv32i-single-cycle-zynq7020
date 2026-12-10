`timescale 1ns/1ps

module core_tb;
    logic clk = 0, reset = 1;
    always #10 clk = ~clk;
    logic [31:0] pc, instruction, address, write_data;
    logic [3:0] strobe, halt_cause;
    logic read_strobe, halted;
    logic [31:0] rom [0:255], ram [0:1023];
    logic run_program = 1;
    logic [31:0] trap_instruction;
    logic complete = 0;
    integer cycles = 0, commits = 0;
    logic [31:0] store_masked;
    string access;

    assign instruction = run_program ? rom[pc[9:2]] : trap_instruction;
    rv32i_core #(.RESET_PC(32'h80000000)) dut (
        .clk(clk), .reset(reset), .pc(pc), .instruction(instruction),
        .data_address(address), .data_read(read_strobe), .data_in(ram[address[11:2]]),
        .data_out(write_data), .data_strobe(strobe), .halted(halted), .halt_cause(halt_cause)
    );

    always @(posedge clk) begin
        if (!reset && run_program && !complete) begin
            cycles = cycles + 1;
            if (dut.exception || halted)
                $fatal(1, "unexpected trap at PC=%h, instruction=%h", pc, instruction);
            commits = commits + 1;
            access = "-";
            store_masked = 0;
            if (read_strobe)
                access = "R";
            if (|strobe) begin
                access = "W";
                for (integer lane = 0; lane < 4; lane = lane + 1)
                    if (strobe[lane]) begin
                        ram[address[11:2]][8*lane +: 8] <= write_data[8*lane +: 8];
                        store_masked[8*lane +: 8] = write_data[8*lane +: 8];
                    end
                store_masked = store_masked >> {address[1:0],3'b000};
            end
            $display("COMMIT %08x %08x %0d %08x %s %08x %08x",
                     pc, instruction, dut.writeback ? dut.rd : 5'd0,
                     dut.writeback ? dut.writeback_data : 32'd0, access,
                     (read_strobe || |strobe) ? address : 32'd0, store_masked);
            if (address == 32'h80000400 && strobe == 4'b1111) begin
                if (write_data != 1)
                    $fatal(1, "assembly program reported failure");
                complete <= 1;
            end
        end
    end

    task automatic expect_trap(input logic [31:0] word, input logic [3:0] cause);
        @(negedge clk);
        reset = 1;
        trap_instruction = word;
        @(negedge clk);
        reset = 0;
        @(negedge clk);
        if (!halted || halt_cause != cause || pc != 32'h80000000 ||
            strobe != 0 || read_strobe || dut.writeback)
            $fatal(1, "failed precise trap: instruction=%h cause=%h", word, halt_cause);
    endtask

    initial begin
        $readmemh("rv32i.mem", rom);
        for (integer i = 0; i < 1024; i = i + 1)
            ram[i] = 0;
        repeat (2) @(negedge clk);
        reset = 0;
        wait (complete);
        @(negedge clk);
        run_program = 0;
        $display("CORE_CPI_PASS cycles=%0d retired=%0d", cycles, commits);
        expect_trap(32'h00100073, 3); // EBREAK
        expect_trap(32'h00000073, 11); // ECALL
        expect_trap(32'hffffffff, 2); // illegal word
        expect_trap(32'h02000033, 2); // MUL is outside RV32I
        expect_trap(32'h0020006f, 0); // JAL with PC+2
        expect_trap(32'h00102083, 4); // LW from address 1
        expect_trap(32'h000020a3, 6); // SW to address 1
        $display("CORE_TRAPS_PASS");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "core simulation timed out");
    end
endmodule
