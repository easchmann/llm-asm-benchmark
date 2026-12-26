.section .rodata
.align 32
mask_h1:
    .quad 0, -1, 0, 0
mask_h2:
    .quad 0, 0, -1, 0
mask_h3:
    .quad 0, 0, 0, -1

.section .text
.globl sort8
.type sort8, @function

// Macro: compare-swap two elements within a YMM register
// Arguments: reg (register), swap_imm (vpermpd immediate), mask_reg (constant mask for higher index)
.macro CMP_SWAP_REG reg swap_imm mask_reg
    vpermpd \swap_imm, \reg, %ymm9
    vpcmpgtq \reg, %ymm9, %ymm10
    vpblendvb %ymm10, %ymm9, \reg, %ymm11   // min = (mask)? swapped : reg
    vpblendvb %ymm10, \reg, %ymm9, %ymm12   // max = (mask)? reg : swapped
    vpblendvb \mask_reg, %ymm12, %ymm11, \reg  // reg = (mask_reg)? max : min
.endm

// Macro: compare-swap corresponding elements between ymm0 and ymm1
.macro CMP_SWAP_CROSS_CORR
    vpcmpgtq %ymm0, %ymm1, %ymm10
    vpblendvb %ymm10, %ymm1, %ymm0, %ymm11
    vpblendvb %ymm10, %ymm0, %ymm1, %ymm12
    vmovdqa %ymm11, %ymm0
    vmovdqa %ymm12, %ymm1
.endm

// Macro: cross non-corresponding (3,4) -> ymm0[3] vs ymm1[0]
.macro CROSS_NON_CORR_34
    vperm2i128 $0x21, %ymm0, %ymm1, %ymm13
    CMP_SWAP_REG %ymm13, $0xD8, %ymm7
    vperm2i128 $0x20, %ymm0, %ymm13, %ymm0
    vperm2i128 $0x31, %ymm13, %ymm1, %ymm1
.endm

// Macro: cross non-corresponding (2,4) -> ymm0[2] vs ymm1[0]
.macro CROSS_NON_CORR_24
    vperm2i128 $0x21, %ymm0, %ymm1, %ymm13
    CMP_SWAP_REG %ymm13, $0xC6, %ymm7
    vperm2i128 $0x20, %ymm0, %ymm13, %ymm0
    vperm2i128 $0x31, %ymm13, %ymm1, %ymm1
.endm

// Macro: cross non-corresponding (3,5) -> ymm0[3] vs ymm1[1]
.macro CROSS_NON_CORR_35
    vperm2i128 $0x21, %ymm0, %ymm1, %ymm13
    CMP_SWAP_REG %ymm13, $0x6C, %ymm8
    vperm2i128 $0x20, %ymm0, %ymm13, %ymm0
    vperm2i128 $0x31, %ymm13, %ymm1, %ymm1
.endm

sort8:
    // Load constant masks for blending (higher index = 1,2,3)
    vmovdqa mask_h1(%rip), %ymm6
    vmovdqa mask_h2(%rip), %ymm7
    vmovdqa mask_h3(%rip), %ymm8

    // Loop counter: n/8
    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz 1f

.loop:
    // Load 8 elements (64 bytes)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    // Stage 1: adjacent pairs
    CMP_SWAP_REG %ymm0, $0xE1, %ymm6   // (0,1)
    CMP_SWAP_REG %ymm0, $0xB4, %ymm8   // (2,3)
    CMP_SWAP_REG %ymm1, $0xE1, %ymm6   // (4,5)
    CMP_SWAP_REG %ymm1, $0xB4, %ymm8   // (6,7)

    // Stage 2: distance 2
    CMP_SWAP_REG %ymm0, $0xC6, %ymm7   // (0,2)
    CMP_SWAP_REG %ymm0, $0x6C, %ymm8   // (1,3)
    CMP_SWAP_REG %ymm1, $0xC6, %ymm7   // (4,6)
    CMP_SWAP_REG %ymm1, $0x6C, %ymm8   // (5,7)

    // Stage 3: middle pairs
    CMP_SWAP_REG %ymm0, $0xD8, %ymm7   // (1,2)
    CMP_SWAP_REG %ymm1, $0xD8, %ymm7   // (5,6)

    // Stage 4: cross corresponding
    CMP_SWAP_CROSS_CORR                // (0,4),(1,5),(2,6),(3,7)

    // Stage 5
    CMP_SWAP_REG %ymm0, $0xD8, %ymm7   // (1,2)
    CROSS_NON_CORR_34                  // (3,4)
    CMP_SWAP_REG %ymm1, $0xD8, %ymm7   // (5,6)

    // Stage 6
    CROSS_NON_CORR_24                  // (2,4)
    CROSS_NON_CORR_35                  // (3,5)

    // Stage 7
    CROSS_NON_CORR_34                  // (3,4)

    // Store back
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .loop

1:
    ret
.size sort8, .-sort8
