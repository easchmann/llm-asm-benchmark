/*
 * gemver implementation for x86-64 (AVX2).
 * System V AMD64 ABI. AT&T syntax.
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 */
#include <sys/cdefs.h>

.text
.balign 32
.globl gemver
.type gemver, @function
gemver:
    /* ------------------------------------------------------------
     * Prologue – save callee-saved registers and arguments passed
     * on the stack (w, x, y, z).
     * ----------------------------------------------------------*/
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save stack arguments: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z */
    movq    16(%rbp), %r12          /* w   */
    movq    24(%rbp), %r13          /* x   */
    movq    32(%rbp), %r14          /* y   */
    movq    40(%rbp), %r15          /* z   */

    /* Register mapping:
     * %rdi = n, %xmm0 = alpha, %xmm1 = beta
     * %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
     */
    movq    %rdi, %r10              /* n   */
    movq    %rsi, %r11              /* A   */
    movq    %rdx, %rbx              /* u1  */
    movq    %rcx, %rbp              /* v1  (reuse %rbp as callee-saved, frame ptr not needed after save) */
    movq    %r8, %rsi               /* u2  */
    movq    %r9, %rdi               /* v2  */

    /* Broadcast alpha / beta to full YMM / XMM */
    vbroadcastsd %xmm0, %ymm1       /* V_ALPHA (ymm) */
    vbroadcastsd %xmm1, %ymm2       /* V_BETA  (ymm) */
    vxorpd      %ymm0, %ymm0, %ymm0 /* V_ZERO  */

    /* ------------------------------------------------------------
     * 1) A += outer(u1,v1) + outer(u2,v2)
     *    Row i : A[i,:] += u1[i]*v1[:] + u2[i]*v2[:]
     * ----------------------------------------------------------*/
    xorq    %rax, %rax              /* i = 0 */
.Louter_i:
    cmpq    %r10, %rax
    jge     .Louter_i_done

    /* Load u1[i], u2[i] and broadcast to YMM */
    vmovsd  (%rbx,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3       /* V_U1 */
    vmovsd  (%rsi,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm5       /* V_U2 */

    /* Pointer to row i of A: A + i*n*8 */
    movq    %r10, %rdx
    imulq   %rax, %rdx              /* i*n */
    salq    $3, %rdx                /* byte offset i*n*8 */
    leaq    (%r11,%rdx), %rdi       /* &A[i][0] */

    xorq    %rdx, %rdx              /* j = 0 */
.Louter_j:
    cmpq    %r10, %rdx
    jge     .Louter_j_done

    /* Process 4 doubles per iteration (AVX2 256-bit) */
    movq    %r10, %rcx
    subq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Louter_j_tail

.Louter_j_vec:
    /* Load v1[j..j+3], v2[j..j+3] */
    vmovupd (%rbp,%rdx,8), %ymm4    /* V_V1 */
    vmovupd (%rdi,%rdx,8), %ymm6    /* V_V2 */

    /* Compute u1[i]*v1 + u2[i]*v2 */
    vmulpd  %ymm3, %ymm4, %ymm4     /* u1[i] * v1 */
    vfmadd231pd %ymm5, %ymm6, %ymm4 /* + u2[i] * v2 */

    /* Load A, add, store */
    vaddpd  (%rdi,%rdx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)

    addq    $4, %rdx
    cmpq    %rdx, %rcx
    jg      .Louter_j_vec

.Louter_j_tail:
    /* Scalar tail */
    cmpq    %r10, %rdx
    jge     .Louter_j_done
.Louter_j_scalar:
    vmovsd  (%rbp,%rdx,8), %xmm4    /* v1[j] */
    vmovsd  (%rdi,%rdx,8), %xmm6    /* v2[j] */
    vmulsd  %xmm3, %xmm4, %xmm4     /* u1[i]*v1[j]  (xmm3 = u1[i]) */
    vfmadd231sd %xmm5, %xmm6, %xmm4 /* + u2[i]*v2[j] (xmm5 = u2[i]) */
    vaddsd  (%rdi,%rdx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rdx,8)
    incq    %rdx
    cmpq    %r10, %rdx
    jl      .Louter_j_scalar

.Louter_j_done:
    incq    %rax
    jmp     .Louter_i
.Louter_i_done:

    /* ------------------------------------------------------------
     * 2) x += beta * A^T * y + z
     *    Column j : x[j] += beta * sum_i A[i,j]*y[i] + z[j]
     * ----------------------------------------------------------*/
    xorq    %rax, %rax              /* j = 0 */
.Latx_j:
    cmpq    %r10, %rax
    jge     .Latx_j_done

    vxorpd  %xmm3, %xmm3, %xmm3     /* accumulator for column j */
    xorq    %rdx, %rdx              /* i = 0 */
.Latx_i:
    cmpq    %r10, %rdx
    jge     .Latx_i_done

    /* y[i] */
    vmovsd  (%r14,%rdx,8), %xmm4
    /* A[i*n + j] */
    movq    %r10, %rsi
    imulq   %rdx, %rsi              /* i*n */
    addq    %rax, %rsi              /* +j */
    vmovsd  (%r11,%rsi,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %rdx
    jmp     .Latx_i

.Latx_i_done:
    /* x[j] += beta*acc + z[j] */
    vmulsd  %xmm1, %xmm3, %xmm3     /* beta * acc (beta in %xmm1) */
    vaddsd  (%r13,%rax,8), %xmm3, %xmm3  /* + x[j] */
    vaddsd  (%r15,%rax,8), %xmm3, %xmm3  /* + z[j] */
    vmovsd  %xmm3, (%r13,%rax,8)    /* store to x[j] */

    incq    %rax
    jmp     .Latx_j
.Latx_j_done:

    /* ------------------------------------------------------------
     * 3) w += alpha * A * x   (x is already updated)
     *    Row i : w[i] += alpha * sum_j A[i,j]*x[j]
     * ----------------------------------------------------------*/
    xorq    %rax, %rax              /* i = 0 */
.Lax_i:
    cmpq    %r10, %rax
    jge     .Lax_i_done

    vxorpd  %ymm3, %ymm3, %ymm3     /* accumulator for w[i] (YMM) */
    xorq    %rdx, %rdx              /* j = 0 */

    /* Row i base address (recompute each outer iteration) */
    movq    %r10, %rsi
    imulq   %rax, %rsi              /* i*n */
    salq    $3, %rsi                /* byte offset */
    leaq    (%r11,%rsi), %rdi       /* &A[i][0] */

.Lax_j:
    cmpq    %r10, %rdx
    jge     .Lax_j_done

    /* Process 4 doubles per iteration */
    movq    %r10, %rcx
    subq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Lax_j_tail

.Lax_j_vec:
    /* Load A[i, j..j+3] and x[j..j+3] */
    vmovupd (%rdi,%rdx,8), %ymm4
    vmovupd (%r13,%rdx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rdx
    cmpq    %rdx, %rcx
    jg      .Lax_j_vec

.Lax_j_tail:
    /* Scalar tail */
    cmpq    %r10, %rdx
    jge     .Lax_j_done
.Lax_j_scalar:
    movq    %r10, %rsi
    imulq   %rax, %rsi
    addq    %rdx, %rsi
    vmovsd  (%r11,%rsi,8), %xmm4
    vmovsd  (%r13,%rdx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3     /* add to low 64 of ymm3 */
    incq    %rdx
    cmpq    %r10, %rdx
    jl      .Lax_j_scalar

.Lax_j_done:
    /* Horizontal sum of %ymm3 (accumulator) */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3     /* alpha * sum (alpha in %xmm0) */
    vaddsd  (%r12,%rax,8), %xmm3, %xmm3  /* + w[i] */
    vmovsd  %xmm3, (%r12,%rax,8)    /* store to w[i] */

    incq    %rax
    jmp     .Lax_i
.Lax_i_done:

    /* ------------------------------------------------------------
     * Epilogue
     * ----------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
