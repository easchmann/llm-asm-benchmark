/*
 * popcount implementation using AVX2 vectorized lookup tables.
 * System V AMD64 ABI: rdi=n, rsi=a, rdx=counts
 */
.section .text
.align 16
.globl popcount
.type popcount, @function
popcount:
    /* Prologue: save callee-saved registers we will use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument setup */
    movq    %rdi, %rbp        /* rbp = n (remaining count) */
    movq    %rsi, %r12        /* r12 = a (input pointer) */
    movq    %rdx, %r13        /* r13 = counts (output pointer) */

    /* Load popcount lookup tables for bytes 0..15 (low nibble) and 0..15 (high nibble) */
    vmovdqa .Ltable_low(%rip), %ymm0      /* ymm0 = popcount[0..15] repeated 16 times */
    vmovdqa .Ltable_high(%rip), %ymm1     /* ymm1 = popcount[0..15] for high nibble */

    vpxor   %ymm2, %ymm2, %ymm2           /* ymm2 = zero */
    vpcmpeqb %ymm3, %ymm3, %ymm3          /* ymm3 = 0xFF */
    vpsrlw  $4, %ymm3, %ymm4              /* ymm4 = 0x0F0F... (mask for high nibble) */
    vmovdqa %ymm3, %ymm5                  /* ymm5 = 0xFF (mask for low nibble) */

.Loop_vec:
    cmpq    $4, %rbp
    jl      .LLoop_scalar_entry

    /* Load 4 x 64-bit integers (256 bits) */
    vmovdqu (%r12), %ymm6

    /* Process low nibbles */
    vpand   %ymm5, %ymm6, %ymm7           /* ymm7 = low nibbles */
    vpshufb %ymm0, %ymm7, %ymm7           /* ymm7 = popcount[low nibble] */

    /* Process high nibbles */
    vpand   %ymm4, %ymm6, %ymm8           /* ymm8 = high nibbles (masked) */
    vpsrlw  $4, %ymm8, %ymm8              /* ymm8 = high nibbles shifted down */
    vpshufb %ymm1, %ymm8, %ymm8           /* ymm8 = popcount[high nibble] */

    /* Sum low + high = popcount per byte */
    vpaddb  %ymm8, %ymm7, %ymm7

    /* Horizontal sum: bytes -> 16-bit sums per 64-bit lane */
    vpsadbw %ymm2, %ymm7, %ymm7           /* ymm7 = 8 x 16-bit sums (per 64-bit lane) */

    /* Extract the four 64-bit results (each in low 16 bits of each 64-bit lane) */
    vmovdqa %ymm7, %ymm8
    vpermq  $0b11011000, %ymm7, %ymm7     /* swap 128-bit lanes */
    vpor    %ymm8, %ymm7, %ymm7           /* combine */

    /* Store results to counts */
    vmovq   %xmm7, (%r13)                 /* store first two counts */
    vextracti128 $1, %ymm7, %xmm8
    vmovq   %xmm8, 16(%r13)               /* store next two counts */

    /* Advance pointers */
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rbp
    jmp     .Loop_vec

.LLoop_scalar_entry:
    testq   %rbp, %rbp
    je      .Ldone

    /* Scalar fallback for remaining 1-3 elements */
    movq    %rbp, %r14
.Loop_scalar:
    movq    (%r12), %r15
    popcnt  %r15, %r15
    movq    %r15, (%r13)
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Loop_scalar

.Ldone:
    /* Epilogue: restore registers */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.section .rodata
.align 32
.Ltable_low:
    /* popcount for low nibble (0..15), repeated 16 times */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.Ltable_high:
    /* popcount for high nibble (0..15), repeated 16 times */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.size popcount, .Ldone - popcount
