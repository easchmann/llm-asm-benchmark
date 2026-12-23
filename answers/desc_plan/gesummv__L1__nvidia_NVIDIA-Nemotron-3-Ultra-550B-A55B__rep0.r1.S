/* gesummv.S - AVX2 implementation of gesummv */
#include <linux/unistd.h>

.section .text
.globl gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument registers (System V AMD64 ABI):
       RDI = n, XMM0 = alpha, XMM1 = beta,
       RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y */

    /* Move arguments to working registers */
    movq    %rdi, %r12            /* R12 = n (outer loop counter) */
    movq    %rsi, %r10            /* R10 = current row of A */
    movq    %rdx, %r11            /* R11 = current row of B */
    /* RCX = tmp (keep as running tmp pointer) */
    /* R8  = x_base (keep constant) */
    /* R9  = y (keep as running y pointer) */

    /* Compute vec_iters = n / 4, rem = n % 4 */
    movq    %r12, %r13
    shrq    $2, %r13              /* R13 = vec_iters */
    movq    %r12, %r14
    andq    $3, %r14              /* R14 = rem */

    /* Compute row_stride = n * 8 (bytes) */
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r15            /* R15 = row_stride */

    /* Compute x_end = x_base + vec_iters * 32 */
    movq    %r13, %rax
    shlq    $5, %rax              /* vec_iters * 32 */
    addq    %r8, %rax
    movq    %rax, %rdi            /* RDI = x_end */

    /* Save alpha and beta in callee-saved XMM registers */
    vmovapd %xmm0, %xmm8          /* XMM8 = alpha */
    vmovapd %xmm1, %xmm9          /* XMM9 = beta */

.L_outer_loop:
    /* Set up running pointers for this row */
    movq    %r10, %rax            /* RAX = current A row pointer */
    movq    %r11, %rdx            /* RDX = current B row pointer */
    movq    %r8,  %rsi            /* RSI = current x pointer (starts at x_base) */

    /* Zero vector accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0   /* YMM0 = sum_A (4 doubles) */
    vxorpd  %ymm1, %ymm1, %ymm1   /* YMM1 = sum_B (4 doubles) */

    /* Vector loop: process 4 doubles per iteration */
.L_vec_loop:
    cmpq    %rsi, %rdi            /* compare RSI (x pointer) with RDI (x_end) */
    jbe     .L_vec_done           /* if RSI >= RDI, exit vector loop */

    vmovupd (%rsi), %ymm2         /* load 4 x elements */
    vmovupd (%rax), %ymm3         /* load 4 A elements */
    vmovupd (%rdx), %ymm4         /* load 4 B elements */

    vmulpd  %ymm2, %ymm3, %ymm3   /* A * x */
    vmulpd  %ymm2, %ymm4, %ymm4   /* B * x */

    vaddpd  %ymm3, %ymm0, %ymm0   /* accumulate sum_A */
    vaddpd  %ymm4, %ymm1, %ymm1   /* accumulate sum_B */

    addq    $32, %rax             /* advance A pointer by 4 doubles */
    addq    $32, %rdx             /* advance B pointer by 4 doubles */
    addq    $32, %rsi             /* advance x pointer by 4 doubles */

    jmp     .L_vec_loop

.L_vec_done:
    /* Horizontal reduction of YMM0 -> XMM0 (sum of 4 doubles) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd       %xmm2, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    /* Horizontal reduction of YMM1 -> XMM1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1

    /* Scalar remainder loop (rem = n % 4) */
    movq    %r14, %rbx            /* RBX = rem */
    testq   %rbx, %rbx
    jz      .L_scalar_done

.L_scalar_loop:
    vmovsd  (%rax), %xmm2         /* load A element */
    vmovsd  (%rdx), %xmm3         /* load B element */
    vmovsd  (%rsi), %xmm4         /* load x element */

    vmulsd  %xmm4, %xmm2, %xmm2   /* A * x */
    vmulsd  %xmm4, %xmm3, %xmm3   /* B * x */

    vaddsd  %xmm2, %xmm0, %xmm0   /* accumulate sum_A */
    vaddsd  %xmm3, %xmm1, %xmm1   /* accumulate sum_B */

    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rbx
    jnz     .L_scalar_loop

.L_scalar_done:
    /* Store tmp[i] = sum_A */
    vmovsd  %xmm0, (%rcx)

    /* Compute y[i] = alpha * sum_A + beta * sum_B */
    vmulsd  %xmm8, %xmm0, %xmm0   /* alpha * sum_A */
    vmulsd  %xmm9, %xmm1, %xmm1   /* beta * sum_B */
    vaddsd  %xmm1, %xmm0, %xmm0   /* y[i] */
    vmovsd  %xmm0, (%r9)          /* store y[i] */

    /* Advance to next row */
    addq    %r15, %r10            /* next row of A */
    addq    %r15, %r11            /* next row of B */
    addq    $8, %rcx              /* next tmp element */
    addq    $8, %r9               /* next y element */

    /* Decrement outer loop counter */
    decq    %r12
    jnz     .L_outer_loop

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
