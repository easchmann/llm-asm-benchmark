/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * x86-64 Linux, System V calling convention
 * Uses VPSHUFB (AVX2) for byte popcount lookup and reduction.
 */

.text
.globl popcount
.type popcount, @function

/* 256-byte lookup table: LUT[i] = popcount(i) for i in 0..255 */
.align 32
LUT:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 4,5,5,6,5,6,6,7,5,6,6,7,6,7,7,8

/* Masks for byte-wise reduction within 64-bit lanes */
.align 16
MASK1:  .quad 0x0707070707070707, 0x0707070707070707
MASK2:  .quad 0x0303030303030303, 0x0303030303030303
MASK4:  .quad 0x0101010101010101, 0x0101010101010101

popcount:
    /* Save callee-saved general-purpose registers */
    pushq   %rbx
    pushq   %rcx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save YMM0-YMM3 (256 bits each) */
    subq    $128, %rsp
    vmovdqu %ymm0, (%rsp)
    vmovdqu %ymm1, 32(%rsp)
    vmovdqu %ymm2, 64(%rsp)
    vmovdqu %ymm3, 96(%rsp)

    /* Set up loop variables */
    movq    %rdi, %r12   /* r12 = n */
    movq    $0, %rbx     /* rbx = i = 0 */

    /* Load LUT into ymm1 (256 bits) */
    leaq    LUT(%rip), %r13
    vmovdqu (%r13), %ymm1

    /* Load masks */
    leaq    MASK1(%rip), %r14
    leaq    MASK2(%rip), %r15

    /* Vector loop: process 4 elements at a time while i + 4 <= n */
.LoopVector:
    /* Check if rbx + 4 <= r12 */
    movq    %rbx, %rax
    addq    $4, %rax
    cmpq    %r12, %rax
    jg      .DoneVector

    /* Load 4 unsigned longs (32 bytes) from a[i] */
    vmovdqu (%rsi, %rbx, 8), %ymm0

    /* VPSHUFB: replace each byte with its popcount */
    vpshufb %ymm1, %ymm0, %ymm0

    /* Now ymm0 has 32 bytes, each is popcount of the corresponding byte (0-8).
       We need to sum every 8 bytes within each 64-bit lane.
       
       Reduction strategy using masked shifts:
       Step 1: Add byte pairs (0+1, 2+3, etc.) -> 4 sums per 64-bit lane
       Step 2: Add those results -> 2 sums per 64-bit lane  
       Step 3: Add those results -> 1 sum per 64-bit lane
    */

    /* Step 1: Add adjacent byte pairs within each 64-bit lane
       Shift right by 8 bits and mask to prevent cross-lane contamination */
    vpand   %ymm0, %ymm0, %ymm2
    vpsrlb  $8, %ymm0, %ymm3
    vmovdqu (%r14), %ymm4
    vpand   %ymm3, %ymm4, %ymm3
    vpadb   %ymm2, %ymm3, %ymm2

    /* Step 2: Add the resulting pairs
       Shift right by 16 bits and mask */
    vpsrlb  $16, %ymm2, %ymm3
    vmovdqu (%r15), %ymm4
    vpand   %ymm3, %ymm4, %ymm3
    vpsrlb  $8, %ymm2, %ymm0
    vpand   %ymm0, %ymm4, %ymm0
    vpadb   %ymm2, %ymm3, %ymm0
    vpsrlb  $16, %ymm2, %ymm2
    vmovdqu (%r14), %ymm3
    vpand   %ymm2, %ymm3, %ymm2
    vpadb   %ymm0, %ymm2, %ymm0

    /* Step 3: Final reduction
       Shift right by 24 bits and add */
    vpsrlb  $24, %ymm0, %ymm2
    vmovdqu (%r14), %ymm3
    vpand   %ymm2, %ymm3, %ymm2
    vpadb   %ymm0, %ymm2, %ymm0

    /* Now each 64-bit lane in ymm0 has the popcount in the low 8 bits,
       with zeros in the upper 56 bits. Store directly to counts. */
    vmovdqu %ymm0, (%rdx, %rbx, 8)

    /* Update index */
    addq    $4, %rbx
    jmp     .LoopVector

.DoneVector:
    /* Scalar tail: process remaining elements (0-3) */
    cmpq    %rbx, %r12
    jge     .DoneScalar

.LoopScalar:
    movq    (%rsi, %rbx, 8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx, %rbx, 8)
    addq    $1, %rbx
    cmpq    %rbx, %r12
    jl      .LoopScalar

.DoneScalar:
    /* Epilogue: restore everything */
    vmovdqu (%rsp), %ymm0
    vmovdqu 32(%rsp), %ymm1
    vmovdqu 64(%rsp), %ymm2
    vmovdqu 96(%rsp), %ymm3
    addq    $128, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rcx
    popq    %rbx
    ret

.size popcount, .-popcount
