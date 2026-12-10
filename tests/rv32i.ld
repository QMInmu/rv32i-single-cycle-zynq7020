ENTRY(_start)
PHDRS {
    code PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}
SECTIONS {
    . = 0x80000000;
    .text : { *(.text.init) *(.text*) } :code
    .rodata : { *(.rodata .rodata.* .srodata .srodata.*) } :code
    ASSERT(SIZEOF(.rodata) == 0, "the test program must initialize its own data")
    . = 0x80000400;
    .tohost : { *(.tohost) } :data
    .data : { *(.data*) } :data
}
