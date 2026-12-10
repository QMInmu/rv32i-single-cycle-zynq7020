.section .text.init,"ax"
.global _start
_start:
    lui sp, 0x80001
    call test_program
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
