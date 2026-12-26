/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * x86-64 Linux, System V calling convention
 * Uses VPSHUFB for byte popcount lookup and reduction.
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

.align 32
MASK_SWAP1:
    .byte 1,0,3,2,5,4,7,6, 9,8,11,10,13,12,15,14
    .byte 1,0,3,2,5,4,7,6, 9,8,11,10,13,12,15,14

MASK_SWAP2:
    .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12
    .byte 2,0,6,4, 10,8,14,12, 2,0,6,4, 10,8,14,12

MASK_SWAP3:
    .byte 4,0, 12,8, 4,0, 12,8, 4,0, 12,8, 4,0, 12,8
    .byte 4,0, 12,8, 4,0, 12,8, 4,0, 12,8, 4,0, 12,8

MASK_ZERO:
    .byte 0xFF,0,0,0,0,0,0,0, 0xFF,0,0,0,0,0,0,0
    .byte 0xFF,0,0,0,0,0,0,0, 0xFF,0,0,0,0,0,0,0

popcount:
    pushq   %rbx
    pushq   %rcx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $160, %rsp
    vmovdqu %ymm0, (%rsp)
    vmovdqu %ymm1, 32(%rsp)
    vmovdqu %ymm2, 64(%rsp)
    vmovdqu %ymm3, 96(%rsp)
    vmovdqu %ymm4, 128(%rsp)

    movq    %rdi, %r12
    movq    $0, %rbx

    leaq    LUT(%rip), %r13
    vmovdqu (%r13), %ymm1

    leaq    MASK_SWAP1(%rip), %r14
    leaq    MASK_SWAP2(%rip), %r15

.LoopVector:
    movq    %rbx, %rax
    addq    $4, %rax
    cmpq    %r12, %rax
    jg      .DoneVector

    vmovdqu (%rsi, %rbx, 8), %ymm0
    vpshufb %ymm1, %ymm0, %ymm0

    /* Step 1: Pair add */
    vmovdqu (%r14), %ymm2
    vpshufb %ymm2, %ymm0, %ymm3
    vpadb   %ymm0, %ymm3, %ymm0

    /* Step 2: Quad add */
    vmovdqu (%r15), %ymm2
    vpshufb %ymm2, %ymm0, %ymm3
    vpadb   %ymm0, %ymm3, %ymm0

    /* Step 3: Oct add */
    leaq    MASK_SWAP3(%rip), %rax
    vmovdqu (%rax), %ymm2
    vpshufb %ymm2, %ymm0, %ymm3
    vpadb   %ymm0, %ymm3, %ymm0

    /* Step 4: Zero out non-result bytes */
    leaq    MASK_ZERO(%rip), %rax
    vmovdqu (%rax), %ymm2
    vpand   %ymm0, %ymm2, %ymm0

    vmovdqu %ymm0, (%rdx, %rbx, 8)
    addq    $4, %rbx
    jmp     .LoopVector

.DoneVector:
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
    vmovdqu (%rsp), %ymm0
    vmovdqu 32(%rsp), %ymm1
    vmovdqu 64(%rsp), %ymm2
    vmovdqu 96(%rsp), %ymm3
    vmovdqu 128(%rsp), %ymm4
    addq    $160, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rcx
    popq    %rbx
    ret

.size popcount, .-popcount
