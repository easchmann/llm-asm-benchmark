/*
 * atax - matrix transpose times matrix times vector
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * Computes y = A^T * (A * x) using tmp as scratch space for A*x.
 * A is m x n row-major.
 */

#include <linux/errno.h>
#include <asm/unistd.h>

.text
.balign 32
.globl atax
.type atax, @function
atax:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument copy & constant precomputation
     *   RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
     * ---------------------------------------------------------- */
    movq    %rsi, %r12            /* R12 = n */
    movq    %rsi, %r14
    salq    $3, %r14              /* R14 = n8 = n * 8 (byte stride between rows) */
    movq    %rsi, %r15
    andq    $-4, %r15             /* R15 = n_vec = n & ~3 (vector loop limit) */
    movq    %rdx, %r13            /* R13 = row_ptr = A (will advance by n8 each row) */
    xorq    %rbx, %rbx            /* RBX = i = 0 */

    /* ------------------------------------------------------------
     * Initialize y[0..n-1] = 0.0
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0   /* YMM0 = 0 */
    xorq    %rax, %rax            /* RAX = j = 0 */
.L_init_y_vec:
    cmpq    %r15, %rax
    jae     .L_init_y_scalar
    vmovupd %ymm0, (%r8,%rax,8)   /* store 4 zeros to y[j] */
    addq    $4, %rax
    jmp     .L_init_y_vec
.L_init_y_scalar:
    cmpq    %r12, %rax
    jae     .L_outer_loop
    movq    $0, (%r8,%rax,8)      /* scalar store 1 zero */
    incq    %rax
    jmp     .L_init_y_scalar

    /* ------------------------------------------------------------
     * Outer loop over rows i = 0 .. m-1
     * ---------------------------------------------------------- */
.L_outer_loop:
    cmpq    %rdi, %rbx
    jae     .L_done               /* if (i >= m) exit */

    /* ---- Part 1: tmp[i] = sum_j A[i*n + j] * x[j] ---- */
    vxorpd  %ymm0, %ymm0, %ymm0   /* YMM0 = 0 (4 partial sums) */
    xorq    %rax, %rax            /* RAX = j = 0 */

.L_dot_vec:
    cmpq    %r15, %rax
    jae     .L_dot_vec_done
    vmovupd (%r13,%rax,8), %ymm1          /* load 4 A elements */
    vmovupd (%rcx,%rax,8), %ymm2          /* load 4 x elements */
    vmulpd  %ymm2, %ymm1, %ymm1           /* A * x */
    vaddpd  %ymm1, %ymm0, %ymm0           /* accumulate */
    addq    $4, %rax
    jmp     .L_dot_vec

.L_dot_vec_done:
    /* Horizontal sum of YMM0 (4 doubles) -> XMM0 low 64 bits */
    vextractf128 $1, %ymm0, %xmm1         /* high 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0           /* add high to low -> [p0+p2, p1+p3] */
    vhaddpd %xmm0, %xmm0, %xmm0           /* hadd -> [total, total] */
    /* result in xmm0[63:0] */

    /* Scalar remainder loop */
    cmpq    %r12, %rax
    jae     .L_dot_store
.L_dot_scalar:
    vmovsd  (%r13,%rax,8), %xmm1          /* load 1 A element */
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1   /* A * x */
    vaddsd  %xmm1, %xmm0, %xmm0           /* accumulate into scalar sum */
    incq    %rax
    cmpq    %r12, %rax
    jb      .L_dot_scalar

.L_dot_store:
    vmovsd  %xmm0, (%r9,%rbx,8)           /* tmp[i] = dot product */

    /* ---- Part 2: y[j] += A[i*n + j] * tmp[i] ---- */
    vbroadcastsd %xmm0, %ymm3             /* YMM3 = [tmp[i], tmp[i], tmp[i], tmp[i]] */
    xorq    %rax, %rax                    /* RAX = j = 0 */

.L_update_vec:
    cmpq    %r15, %rax
    jae     .L_update_scalar
    vmovupd (%r13,%rax,8), %ymm1          /* load 4 A elements */
    vmulpd  %ymm3, %ymm1, %ymm1           /* A * tmp[i] */
    vmovupd (%r8,%rax,8), %ymm2           /* load 4 y elements */
    vaddpd  %ymm1, %ymm2, %ymm2           /* y += A * tmp[i] */
    vmovupd %ymm2, (%r8,%rax,8)           /* store back to y */
    addq    $4, %rax
    jmp     .L_update_vec

.L_update_scalar:
    cmpq    %r12, %rax
    jae     .L_next_row
    vmovsd  (%r13,%rax,8), %xmm1          /* load 1 A element */
    vmulsd  %xmm0, %xmm1, %xmm1           /* A * tmp[i] */
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1    /* y += ... */
    vmovsd  %xmm1, (%r8,%rax,8)           /* store back to y */
    incq    %rax
    jmp     .L_update_scalar

.L_next_row:
    addq    %r14, %r13            /* row_ptr += n8 */
    incq    %rbx                  /* i++ */
    jmp     .L_outer_loop

.L_done:
    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
