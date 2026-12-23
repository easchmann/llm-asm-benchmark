#include <x86intrin.h> /* Not strictly needed for .S but good for macros */

/* 
 * void gesummv(long n, double alpha, double beta, 
 *              const double *A, const double *B, 
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 * RDI = n
 * XMM0 = alpha
 * XMM1 = beta
 * RCX = A
 * R8  = B
 * R9  = tmp
 * Stack (RSP+8) = x
 * Stack (RSP+16) = y
 */

.section .text
.balign 32
.globl gesummv
.type gesummv, @function
gesummv:
    /* Prologue: Save callee-saved registers */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (x, y) before stack shifts further */
    /* RSP+8 (ret) + 8*4 (saved regs) = RSP+40 for x, RSP+48 for y */
    movq    40(%rsp), %rsi        /* %rsi = x */
    movq    48(%rsp), %rdi        /* %rdi = y */

    /* Save scalar arguments */
    movq    %rdi, %r13            /* %r13 = y_base */
    movq    %r9,  %r12            /* %r12 = tmp_base */
    movq    %rdi, %r15            /* %r15 = n (saved from RDI initially, but RDI is y now) */
    /* Correction: RDI held n on entry. We moved y to RDI. n is lost. */
    /* RDI entry = n. We need n. */
    movq    %rdi, %r10            /* %r10 = n (from entry RDI) */
    /* Now load x, y from stack using original RSP offsets relative to entry */
    /* Entry RSP: ret @ 0, x @ 8, y @ 16 */
    /* After 5 pushes (rbp, r12, r13, r14, r15), stack is 40 bytes deeper */
    /* x @ 8 + 40 = 48(%rsp), y @ 16 + 40 = 56(%rsp) */
    movq    48(%rsp), %rsi        /* %rsi = x */
    movq    56(%rsp), %rdi        /* %rdi = y */
    movq    %rdi, %r13            /* %r13 = y_base */
    movq    %r9,  %r12            /* %r12 = tmp_base */
    movq    %r10, %r15            /* %r15 = n */

    /* Save vector arguments */
    vmovapd %xmm0, %xmm6          /* %xmm6 = alpha */
    vmovapd %xmm1, %xmm7          /* %xmm7 = beta */

    /* Setup matrix pointers */
    movq    %rcx, %rax            /* %rax = A_row (current) */
    movq    %r8,  %rdx            /* %rdx = B_row (current) */
    movq    %r12, %rcx            /* %rcx = tmp_ptr (current) */
    /* %rdi = y_ptr (current) */

    /* Precompute row stride in bytes: n * 8 */
    movq    %r15, %r11
    salq    $3, %r11              /* %r11 = row_stride = n * 8 */

    /* Precompute vector loop limit (n & ~3) */
    movq    %r15, %r14
    andq    $-4, %r14             /* %r14 = n_vec */

    /* Outer loop counter */
    xorl    %r8d, %r8d            /* %r8 = i = 0 */

.outer_loop:
    cmpq    %r15, %r8
    jge     .outer_done

    /* Initialize accumulators for row i */
    vxorpd  %ymm0, %ymm0, %ymm0   /* YMM0 = A_acc */
    vxorpd  %ymm1, %ymm1, %ymm1   /* YMM1 = B_acc */

    /* Inner loop counter */
    xorl    %r9d, %r9d            /* %r9 = j = 0 */

.vec_loop:
    cmpq    %r14, %r9
    jge     .rem_loop

    /* Load 4 doubles from A, B, x */
    vmovupd (%rax,%r9,8), %ymm2   /* YMM2 = A[i, j:j+3] */
    vmovupd (%rdx,%r9,8), %ymm3   /* YMM3 = B[i, j:j+3] */
    vmovupd (%rsi,%r9,8), %ymm4   /* YMM4 = x[j:j+3] */

    /* FMA: acc += M * x (AVX2: VMULPD + VADDPD) */
    vmulpd  %ymm4, %ymm2, %ymm2   /* YMM2 = A * x */
    vaddpd  %ymm2, %ymm0, %ymm0   /* YMM0 += A * x */

    vmulpd  %ymm4, %ymm3, %ymm3   /* YMM3 = B * x */
    vaddpd  %ymm3, %ymm1, %ymm1   /* YMM1 += B * x */

    addq    $4, %r9
    jmp     .vec_loop

.rem_loop:
    cmpq    %r15, %r9
    jge     .hsum

    /* Scalar remainder */
    vmovsd  (%rax,%r9,8), %xmm2
    vmovsd  (%rdx,%r9,8), %xmm3
    vmovsd  (%rsi,%r9,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0   /* Low 64 bits of YMM0 */

    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1   /* Low 64 bits of YMM1 */

    incq    %r9
    jmp     .rem_loop

.hsum:
    /* Horizontal sum YMM0 -> XMM0 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* Result in xmm0[0] */

    /* Horizontal sum YMM1 -> XMM1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   /* Result in xmm1[0] */

    /* Scale by alpha, beta */
    vmulsd  %xmm6, %xmm0, %xmm0   /* alpha * (A*x) */
    vmulsd  %xmm7, %xmm1, %xmm1   /* beta * (B*x) */

    /* Store to tmp and y */
    vmovsd  %xmm0, (%rcx)
    vmovsd  %xmm1, (%rdi)

    /* Advance row pointers */
    addq    %r11, %rax            /* A_row += stride */
    addq    %r11, %rdx            /* B_row += stride */
    addq    $8, %rcx              /* tmp_ptr += 8 */
    addq    $8, %rdi              /* y_ptr += 8 */

    incq    %r8                   /* i++ */
    jmp     .outer_loop

.outer_done:
    /* y += tmp (vectorized) */
    /* Reset pointers */
    movq    %r12, %rax            /* %rax = tmp_base */
    movq    %r13, %rdx            /* %rdx = y_base */
    xorl    %r9d, %r9d            /* %r9 = k = 0 */

.add_vec_loop:
    cmpq    %r14, %r9
    jge     .add_rem_loop

    vmovupd (%rax,%r9,8), %ymm0
    vaddpd  (%rdx,%r9,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r9,8)
    addq    $4, %r9
    jmp     .add_vec_loop

.add_rem_loop:
    cmpq    %r15, %r9
    jge     .epilogue

    vmovsd  (%rax,%r9,8), %xmm0
    vaddsd  (%rdx,%r9,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r9,8)
    incq    %r9
    jmp     .add_rem_loop

.epilogue:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size gesummv, .-gesummv
