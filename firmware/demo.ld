ENTRY(_start)
MEMORY {
    ROM (rx) : ORIGIN = 0, LENGTH = 2K
    RAM (rw) : ORIGIN = 0x1000, LENGTH = 1K
}
SECTIONS {
    .text : { *(.text.init) *(.text .text.*) } > ROM
    .rodata : { *(.rodata .rodata.* .srodata .srodata.*) } > ROM
    .data : { *(.data .data.* .sdata .sdata.*) } > RAM
    .bss (NOLOAD) : { *(.bss .bss.* .sbss .sbss.*) *(COMMON) } > RAM
    __stack_top = ORIGIN(RAM) + LENGTH(RAM);
    ASSERT(SIZEOF(.rodata) == 0 && SIZEOF(.data) == 0 && SIZEOF(.bss) == 0,
           "demo firmware must use only code and stack")
}
