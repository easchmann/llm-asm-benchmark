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
.p2align 4

// Macro: compare-swap two elements within a YMM register using vpermq (AVX2)
// Arguments: reg (register), perm_imm (vpermq immediate), blend_mask (constant mask for higher index)
.macro CMP_SWAP_REG reg perm_imm blend_mask
    vpermq $\perm_imm, \reg, %ymm9
    vpcmpgtq \reg, %ymm9, %ymm10
    vblendvpd %ymm10, %ymm9, \reg, %ymm11   // min = (reg > swapped) ? swapped : reg
    vblendvpd %ymm10, \reg, %ymm9, %ymm12   // max = (reg > swapped) ? reg : swapped
    vblendvpd \blend_mask, %ymm12, %ymm11, \reg  // reg = (blend_mask) ? max : min
.endm

// Macro: compare-swap corresponding elements between ymm0 and ymm1
.macro CMP_SWAP_CROSS_CORR
    vpcmpgtq %ymm0, %ymm1, %ymm10
    vblendvpd %ymm10, %ymm1, %ymm0, %ymm11
    vblendvpd %ymm10, %ymm0, %ymm1, %ymm12
    vmovdqa %ymm11, %ymm0
    vmovdqa %ymm12, %ymm1
.endm

// Macro: cross non-corresponding compare-swap via temporary ymm13
// Arguments: perm_imm (vpermq immediate for ymm13), blend_mask
.macro CROSS_NON_CORR perm_imm blend_mask
    vperm2i128 $0x21, %ymm0, %ymm1, %ymm13  // ymm13 = [ymm0[2], ymm0[3], ymm1[0], ymm1[1]]
    CMP_SWAP_REG %ymm13, \perm_imm, \blend_mask
    vperm2i128 $0x20, %ymm0, %ymm13, %ymm0  // restore ymm0 high half
    vperm2i128 $0x31, %ymm13, %ymm1, %ymm1  // restore ymm1 low half
.endm

sort8:
    // Load constant blend masks
    vmovdqa mask_h1(%rip), %ymm6
    vmovdqa mask_h2(%rip), %ymm7
    vmovdqa mask_h3(%rip), %ymm8

    // Loop counter: n / 8
    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz .Lend

.Lloop:
    // Load 8 elements (64 bytes)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    // Stage 1: Sort first 4 (ymm0) - adjacent pairs
    CMP_SWAP_REG %ymm0, 0xE1, %ymm6   // (0,1)
    CMP_SWAP_REG %ymm0, 0xB4, %ymm8   // (2,3)
    // Stage 2: Sort first 4 - distance 2
    CMP_SWAP_REG %ymm0, 0xC6, %ymm7   // (0,2)
    CMP_SWAP_REG %ymm0, 0x6C, %ymm8   // (1,3)
    // Stage 3: Sort first 4 - middle pair
    CMP_SWAP_REG %ymm0, 0xD8, %ymm7   // (1,2)

    // Stage 4: Sort second 4 (ymm1) - adjacent pairs
    CMP_SWAP_REG %ymm1, 0xE1, %ymm6   // (4,5)
    CMP_SWAP_REG %ymm1, 0xB4, %ymm8   // (6,7)
    // Stage 5: Sort second 4 - distance 2
    CMP_SWAP_REG %ymm1, 0xC6, %ymm7   // (4,6)
    CMP_SWAP_REG %ymm1, 0x6C, %ymm8   // (5,7)
    // Stage 6: Sort second 4 - middle pair
    CMP_SWAP_REG %ymm1, 0xD8, %ymm7   // (5,6)

    // Stage 7: Merge step 1 - cross corresponding (0,4),(1,5),(2,6),(3,7)
    CMP_SWAP_CROSS_CORR

    // Stage 8: Merge evens (0,2,4,6) and odds (1,3,5,7) - distance 2 within each register
    CMP_SWAP_REG %ymm0, 0xC6, %ymm7   // (0,2)
    CMP_SWAP_REG %ymm1, 0xC6, %ymm7   // (4,6)
    CMP_SWAP_REG %ymm0, 0x6C, %ymm8   // (1,3)
    CMP_SWAP_REG %ymm1, 0x6C, %ymm8   // (5,7)

    // Stage 9: Merge evens (2,4) and odds (3,5) - cross non-corresponding
    CROSS_NON_CORR 0xC6, %ymm7        // (2,4) -> swap indices 0,2 in ymm13
    CROSS_NON_CORR 0x6C, %ymm8        // (3,5) -> swap indices 1,3 in ymm13

    // Stage 10: Final cleanup - (1,2), (3,4), (5,6)
    CMP_SWAP_REG %ymm0, 0xD8, %ymm7   // (1,2)
    CROSS_NON_CORR 0xD8, %ymm7        // (3,4) -> swap indices 1,2 in ymm13
    CMP_SWAP_REG %ymm1, 0xD8, %ymm7   // (5,6)

    // Store back
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Lend:
    ret
.size sort8, .-sort8
