/*
 * gesummv: y = alpha * A * x + beta * B * x
 * x86-64 assembly with AVX2 (no AVX-512, no FMA)
 * System V AMD64 ABI, GNU assembler (AT&T syntax)
 */

#include <stddef.h>

/* Register mapping (System V AMD64):
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = B
 *   rcx = tmp
 *   r8  = x
 *   r9  = y
 *
 * Callee-saved registers used: rbx, r12, r13, r14, r15
 */

.section .text
.align 16
.globl gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers for preservation across loops */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = A */
    movq    %rdx, %r14        /* r14 = B */
    movq    %rcx, %r15        /* r15 = tmp */
    movq    %r8,  %r10        /* r10 = x (caller-saved, but convenient) */
    movq    %r9,  %r11        /* r11 = y */

    /* Save alpha, beta in xmm registers and broadcast to YMM */
    movapd  %xmm0, %xmm2      /* xmm2 = alpha */
    movapd  %xmm1, %xmm3      /* xmm3 = beta */
    vbroadcastsd %xmm2, %ymm4 /* ymm4 = [alpha, alpha, alpha, alpha] */
    vbroadcastsd %xmm3, %ymm5 /* ymm5 = [beta, beta, beta, beta] */

    /* ================================================================
     * First kernel: tmp = A * x
     * ================================================================ */
    xorq    %rbx, %rbx        /* i = 0 */

.LouterA:
    cmpq    %r12, %rbx
    jge     .LendOuterA

    /* Zero accumulator (4 partial sums) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Row pointer: A + i * n * 8 */
    movq    %rbx, %rax
    imulq   %r12, %rax        /* rax = i * n */
    leaq    (%r13,%rax,8), %rdi   /* rdi = &A[i*n] */
    movq    %r10, %rsi        /* rsi = x */

    /* Vector loop: process 4 doubles per iteration */
    movq    %r12, %rcx
    shrq    $2, %rcx          /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .LscalarA

    .p2align 4
.LvecA:
    vmovupd (%rdi), %ymm1          /* load 4 elements of A */
    vmovupd (%rsi), %ymm2          /* load 4 elements of x */
    vmulpd  %ymm1, %ymm2, %ymm1    /* ymm1 = A * x */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate */
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .LvecA

.LscalarA:
    /* Remainder loop (n % 4) */
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .LhorizA

    .p2align 4
.LscalarLoopA:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    /* accumulate into low 64 bits of ymm0 */
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .LscalarLoopA

.LhorizA:
    /* Horizontal sum of ymm0 -> xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    /* Store result to tmp[i] */
    vmovsd       %xmm0, (%r15,%rbx,8)

    incq    %rbx
    jmp     .LouterA

.LendOuterA:

    /* ================================================================
     * Second kernel: y = alpha * tmp + beta * (B * x)
     * ================================================================ */
    xorq    %rbx, %rbx        /* i = 0 */

.LouterB:
    cmpq    %r12, %rbx
    jge     .LendOuterB

    /* Zero accumulator for B*x */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Row pointer: B + i * n * 8 */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rdi   /* rdi = &B[i*n] */
    movq    %r10, %rsi            /* rsi = x */

    /* Vector loop for B*x */
    movq    %r12, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .LscalarB

    .p2align 4
.LvecB:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .LvecB

.LscalarB:
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .LhorizB

    .p2align 4
.LscalarLoopB:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .LscalarLoopB

.LhorizB:
    /* Horizontal sum of B*x row */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    /* xmm0 now holds sum(B[i,:] * x) */

    /* Multiply by beta */
    vmulsd  %xmm3, %xmm0, %xmm0          /* beta * (B*x) */

    /* Load tmp[i] and multiply by alpha */
    vmovsd  (%r15,%rbx,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1          /* alpha * tmp[i] */

    /* Accumulate */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Store y[i] */
    vmovsd  %xmm0, (%r11,%rbx,8)

    incq    %rbx
    jmp     .LouterB

.LendOuterB:

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
