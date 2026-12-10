`timescale 1ns/1ps

module rv32i_core #(
    parameter logic [31:0] RESET_PC = 32'h00000000
) (
    input  logic        clk,
    input  logic        reset,
    output logic [31:0] pc,
    input  logic [31:0] instruction,
    output logic [31:0] data_address,
    output logic        data_read,
    input  logic [31:0] data_in,
    output logic [31:0] data_out,
    output logic [3:0]  data_strobe,
    output logic        halted,
    output logic [3:0]  halt_cause
);
    logic [31:0] registers [0:31];
    logic [31:0] register_valid;
    wire [4:0] rd = instruction[11:7];
    wire [4:0] rs1 = instruction[19:15];
    wire [4:0] rs2 = instruction[24:20];
    wire [2:0] funct3 = instruction[14:12];
    wire [6:0] funct7 = instruction[31:25];
    wire [31:0] a = (rs1 != 0 && register_valid[rs1]) ? registers[rs1] : 32'b0;
    wire [31:0] b = (rs2 != 0 && register_valid[rs2]) ? registers[rs2] : 32'b0;
    wire [31:0] imm_i = {{20{instruction[31]}}, instruction[31:20]};
    wire [31:0] imm_s = {{20{instruction[31]}}, instruction[31:25], instruction[11:7]};
    wire [31:0] imm_b = {{19{instruction[31]}}, instruction[31], instruction[7],
                          instruction[30:25], instruction[11:8], 1'b0};
    wire [31:0] imm_u = {instruction[31:12], 12'b0};
    wire [31:0] imm_j = {{11{instruction[31]}}, instruction[31], instruction[19:12],
                          instruction[20], instruction[30:21], 1'b0};
    wire [31:0] pc_plus_four = pc + 4;
    wire is_imm_alu = instruction[6:0] == 7'b0010011;
    wire is_store = instruction[6:0] == 7'b0100011;
    wire [31:0] operand_b = is_imm_alu ? imm_i : b;
    wire [4:0] shift = operand_b[4:0];
    wire [31:0] address = a + (is_store ? imm_s : imm_i);

    logic [31:0] next_pc, alu_result, load_result, writeback_data;
    logic [31:0] shifted_load, store_word;
    logic [3:0] store_mask, exception_cause;
    logic decode_writeback, load, branch, redirected, exception;
    wire writeback = !reset && !halted && !exception && decode_writeback && rd != 0;

    always_comb begin
        shifted_load = data_in >> {address[1:0], 3'b000};
        case (funct3)
            3'b000: load_result = {{24{shifted_load[7]}}, shifted_load[7:0]};
            3'b001: load_result = {{16{shifted_load[15]}}, shifted_load[15:0]};
            3'b100: load_result = {24'b0, shifted_load[7:0]};
            3'b101: load_result = {16'b0, shifted_load[15:0]};
            default: load_result = data_in;
        endcase
    end

    always_comb begin
        case (funct3)
            3'b000: alu_result = (!is_imm_alu && instruction[30]) ? a - b : a + operand_b;
            3'b001: alu_result = a << shift;
            3'b010: alu_result = {31'b0, $signed(a) < $signed(operand_b)};
            3'b011: alu_result = {31'b0, a < operand_b};
            3'b100: alu_result = a ^ operand_b;
            3'b101: begin
                if (instruction[30])
                    alu_result = $signed(a) >>> shift;
                else
                    alu_result = a >> shift;
            end
            3'b110: alu_result = a | operand_b;
            3'b111: alu_result = a & operand_b;
            default: alu_result = 0;
        endcase
    end

    always_comb begin
        case (funct3)
            3'b000: branch = a == b;
            3'b001: branch = a != b;
            3'b100: branch = $signed(a) < $signed(b);
            3'b101: branch = $signed(a) >= $signed(b);
            3'b110: branch = a < b;
            3'b111: branch = a >= b;
            default: branch = 0;
        endcase
    end

    always_comb begin
        next_pc = pc_plus_four;
        writeback_data = alu_result;
        decode_writeback = 0;
        redirected = 0;
        load = 0;
        store_mask = 0;
        store_word = b << {address[1:0], 3'b000};
        exception = 0;
        exception_cause = 4'd2;

        case (instruction[6:0])
            7'b0110111: begin
                decode_writeback = 1;
                writeback_data = imm_u;
            end
            7'b0010111: begin
                decode_writeback = 1;
                writeback_data = pc + imm_u;
            end
            7'b1101111: begin
                decode_writeback = 1;
                writeback_data = pc_plus_four;
                next_pc = pc + imm_j;
                redirected = 1;
            end
            7'b1100111: begin
                decode_writeback = 1;
                writeback_data = pc_plus_four;
                next_pc = address & 32'hfffffffe;
                redirected = 1;
                exception = funct3 != 0;
            end
            7'b1100011: begin
                exception = funct3 == 3'b010 || funct3 == 3'b011;
                if (branch) begin
                    next_pc = pc + imm_b;
                    redirected = 1;
                end
            end
            7'b0000011: begin
                load = 1;
                decode_writeback = 1;
                writeback_data = load_result;
                case (funct3)
                    3'b000, 3'b100: begin end
                    3'b001, 3'b101: begin
                        exception = address[0];
                        exception_cause = 4;
                    end
                    3'b010: begin
                        exception = address[1:0] != 0;
                        exception_cause = 4;
                    end
                    default: exception = 1;
                endcase
            end
            7'b0100011: begin
                case (funct3)
                    3'b000: store_mask = 4'b0001 << address[1:0];
                    3'b001: begin
                        store_mask = 4'b0011 << address[1:0];
                        exception = address[0];
                        exception_cause = 6;
                    end
                    3'b010: begin
                        store_mask = 4'b1111;
                        exception = address[1:0] != 0;
                        exception_cause = 6;
                    end
                    default: exception = 1;
                endcase
            end
            7'b0010011: begin
                decode_writeback = 1;
                if (funct3 == 3'b001)
                    exception = funct7 != 0;
                if (funct3 == 3'b101)
                    exception = funct7 != 0 && funct7 != 7'b0100000;
            end
            7'b0110011: begin
                decode_writeback = 1;
                exception = funct7 != 0 &&
                    !(funct7 == 7'b0100000 && (funct3 == 0 || funct3 == 5));
            end
            7'b0001111: exception = funct3 != 0; // FENCE, ordered by the single-cycle bus
            7'b1110011: begin
                exception = 1;
                if (instruction == 32'h00100073)
                    exception_cause = 3; // EBREAK
                if (instruction == 32'h00000073)
                    exception_cause = 11; // ECALL from the machine-mode execution environment
            end
            default: exception = 1;
        endcase

        if (!exception && redirected && next_pc[1:0] != 0) begin
            exception = 1;
            exception_cause = 0;
        end
    end

    // The address and request depend on decode only. The read value feeds writeback.
    assign data_address = address;
    assign data_read = load && !reset && !halted && !exception;
    assign data_out = store_word;
    assign data_strobe = (!reset && !halted && !exception) ? store_mask : 4'b0;

    always_ff @(posedge clk) begin
        if (reset) begin
            pc <= RESET_PC;
            register_valid <= 0;
            halted <= 0;
            halt_cause <= 0;
        end else if (!halted) begin
            if (exception) begin
                halted <= 1;
                halt_cause <= exception_cause;
            end else begin
                pc <= next_pc;
                if (writeback) begin
                    registers[rd] <= writeback_data;
                    register_valid[rd] <= 1;
                end
            end
        end
    end
endmodule
