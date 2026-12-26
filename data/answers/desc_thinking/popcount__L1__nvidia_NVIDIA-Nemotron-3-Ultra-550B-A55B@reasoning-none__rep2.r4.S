/*
 * popcount implementation using AVX2 instructions
 * Computes the number of set bits (population count) for each 64-bit element
 * in array 'a' and stores results in array 'counts'.
 *
 * System V AMD64 calling convention:
 *   rdi = n (number of elements)
 *   rsi = a (input array of unsigned long)
 *   rdx = counts (output array of long)
 */

.text
.align 16
.globl popcount
.type popcount, @function

popcount:
    /* Prologue - save callee-saved registers we'll use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers for preservation */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* a */
    movq    %rdx, %r14        /* counts */

    /* Check if n is small enough for scalar fallback */
    cmpq    $4, %r12
    jl      .L_scalar_loop

    /* Pre-compute constants in vector registers */
    vmovdqa LC0(%rip), %ymm0     /* 0x0101010101010101 for byte-wise population count */
    vmovdqa LC1(%rip), %ymm1     /* 0x0F0F0F0F0F0F0F0F mask for nibble extraction */
    vmovdqa LC2(%rip), %ymm2     /* 0x00FF00FF00FF00FF mask for 16-bit sums */
    vmovdqa LC3(%rip), %ymm3     /* 0x0000FFFF0000FFFF mask for 32-bit sums */

    /* Main vectorized loop - process 4 elements per iteration (256-bit = 4x64-bit) */
    xorq    %rax, %rax            /* index = 0 */
    movq    %r12, %r15
    shrq    $2, %r15              /* r15 = n / 4 */

.L_vector_loop:
    /* Load 4 elements from a */
    vmovdqu (%r13,%rax,8), %ymm4

    /* Population count using parallel bit count algorithm */
    /* Step 1: Count bits in each byte using PSHUFB lookup */
    vmovdqa %ymm4, %ymm5
    vpand   %ymm1, %ymm4, %ymm4           /* Low nibbles */
    vpsrlq  $4, %ymm5, %ymm5              /* High nibbles */
    vpand   %ymm1, %ymm5, %ymm5

    /* Use PSHUFB for nibble population count (0-15 -> 0-4) */
    vpshufb LC_nibble_lut(%rip), %ymm4, %ymm4
    vpshufb LC_nibble_lut(%rip), %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4           /* Byte population counts (0-8) */

    /* Step 2: Sum bytes to 16-bit counts */
    vpmaddubsw %ymm0, %ymm4, %ymm4        /* 16-bit sums (0-16) */

    /* Step 3: Sum 16-bit to 32-bit */
    vpmaddwd  %ymm2, %ymm4, %ymm4         /* 32-bit sums (0-32) */

    /* Step 4: Sum 32-bit to 64-bit */
    vpsrlq    $32, %ymm4, %ymm5
    vpaddd    %ymm5, %ymm4, %ymm4         /* 64-bit results in low 32 bits of each 64-bit lane */

    /* Store results - use 64-bit stores to write full 64-bit values */
    vmovq   %xmm4, (%r14,%rax,8)          /* Store first 2 results */
    vextracti128 $1, %ymm4, %xmm5
    vmovq   %xmm5, 16(%r14,%rax,8)        /* Store next 2 results */

    /* Next iteration */
    addq    $4, %rax
    decq    %r15
    jnz     .L_vector_loop

    /* Handle remainder elements (n % 4) */
    movq    %r12, %r15
    andq    $3, %r15
    testq   %r15, %r15
    jz      .L_done

.L_remainder_loop:
    /* Scalar popcount for remaining elements */
    movq    (%r13,%rax,8), %rdi
    popcnt  %rdi, %rdi
    movq    %rdi, (%r14,%rax,8)
    incq    %rax
    decq    %r15
    jnz     .L_remainder_loop

.L_done:
    /* Clean up upper vector state */
    vzeroupper

    /* Epilogue - restore registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.L_scalar_loop:
    /* Scalar fallback for small n */
    xorq    %rax, %rax
.L_scalar:
    movq    (%r13,%rax,8), %rdi
    popcnt  %rdi, %rdi
    movq    %rdi, (%r14,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_scalar
    jmp     .L_done

/* Constants section */
.section .rodata
.align 32

/* 0x0101010101010101 repeated for 256-bit */
LC0:
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101

/* 0x0F0F0F0F0F0F0F0F mask for nibble extraction */
LC1:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F

/* 0x00FF00FF00FF00FF mask for 16-bit sums */
LC2:
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF

/* 0x0000FFFF0000FFFF mask for 32-bit sums */
LC3:
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF

/* Nibble population count lookup table for PSHUFB */
/* Index 0-15 -> popcount(0)-popcount(15) = 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4 */
LC_nibble_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
.size popcount, .-popcount
