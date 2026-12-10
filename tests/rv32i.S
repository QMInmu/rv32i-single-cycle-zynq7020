.section .text.init,"ax"
.global _start
_start:
    lui x5, 0x81234
    auipc x6, 0
    addi x7, zero, -37
    addi x8, zero, 9
    add x9, x7, x8
    sub x10, x7, x8
    sll x11, x8, x8
    srl x12, x5, x8
    sra x13, x5, x8
    slt x14, x7, x8
    sltu x15, x7, x8
    xor x16, x5, x7
    or x17, x5, x7
    and x18, x5, x7
    slti x19, x7, 0
    sltiu x20, x8, -1
    xori x21, x5, -1
    ori x22, x8, 32
    andi x23, x16, 255
    slli x24, x8, 31
    srli x25, x5, 31
    srai x26, x5, 31
    addi x0, x8, 44
    addi x27, x0, 1
    fence iorw, iorw

    la x28, data_word
    sw x5, 0(x28)
    lw x29, 0(x28)
    sb x7, 1(x28)
    sh x7, 2(x28)
    lb x30, 1(x28)
    lbu x31, 1(x28)
    lh x1, 2(x28)
    lhu x2, 2(x28)
    lw x3, 0(x28)
    lb x4, 3(x28)
    sw x3, 4(x28)
    lw x4, -4(x28)
    sb x8, 0(x28)
    sb x8, 3(x28)
    sh x5, 0(x28)
    lw x3, 0(x28)

    beq x7, x8, fail
    bne x7, x7, fail
    blt x8, x7, fail
    bge x7, x8, fail
    bltu x7, x8, fail
    bgeu x8, x7, fail
    beq x7, x7, 1f
    j fail
1:  bne x7, x8, 2f
    j fail
2:  blt x7, x8, 3f
    j fail
3:  bge x8, x7, 4f
    j fail
4:  bltu x8, x7, 5f
    j fail
5:  bgeu x7, x8, 6f
    j fail
6:  jal x1, subroutine
    la x5, pass
    addi x5, x5, 1
    jalr x6, x5, 0
    j fail
subroutine:
    addi x8, x8, -1
    bne x8, zero, subroutine
    jalr x0, x1, 0
pass:
    addi a0, zero, 1
    j done
fail:
    addi a0, zero, 3
done:
    la a1, tohost
    sw a0, 0(a1)
1:  j 1b

.section .tohost,"aw"
.balign 8
.global tohost
tohost:
    .dword 0
.global fromhost
fromhost:
    .dword 0

.section .data,"aw"
.balign 4
data_word:
    .word 0, 0
