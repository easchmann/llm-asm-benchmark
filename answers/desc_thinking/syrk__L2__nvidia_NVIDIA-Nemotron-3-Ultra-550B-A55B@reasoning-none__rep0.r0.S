/*  syrk.s  –  symmetric rank-k update:  C = alpha*A*A^T + beta*C
 *
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  C is n×n (row-major),  only the lower triangle (j ≤ i) is updated.
 *  A is n×m (row-major).  No aliasing between C and A.  n,m ≥ 1.
 *
 *  x86-64 System V ABI, GNU assembler, AT&T syntax.
 *  Uses SSE2 / AVX / AVX2 instructions (no AVX-512).
 */
#include <sys/asm.h>

.section .text
.p2align 5
.globl  syrk
.type   syrk,@function

/*--------------------------------------------------------------
 * Register map on entry (System V AMD64 ABI)
 *   %rdi = n          (rows / cols of C, rows of A)
 *   %rsi = m          (columns of A)
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rdx = C          (double *, size n*n)
 *   %rcx = A          (const double *, size n*m)
 *--------------------------------------------------------------*/
syrk:
    /*----------------------------------------------------------
     * Prologue: save callee-saved registers we will clobber.
     *----------------------------------------------------------*/
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*----------------------------------------------------------
     * Copy arguments to non-volatile registers for the whole run
     *----------------------------------------------------------*/
    movq    %rdi, %r14            /* n */
    movq    %rsi, %r15            /* m */
    movq    %rdx, %r12            /* C */
    movq    %rcx, %r13            /* A */

    /* broadcast alpha and beta to full YMM registers */
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = beta  */

    /*----------------------------------------------------------
     * Outer loop over i = 0 .. n-1
     *----------------------------------------------------------*/
    xorl    %eax, %eax            /* i = 0 */
    .p2align 4
.L_outer_i:
    /*----------------------------------------------------------
     * r8  = pointer to row i of A  (A + i*m)
     *----------------------------------------------------------*/
    movq    %r13, %r8
    imulq   %r15, %rax            /* i*m   (rax = i) */
    leaq    (%r8,%rax,8), %r8     /* r8 = A + i*m*sizeof(double) */

    /*----------------------------------------------------------
     * Inner loop over k = 0 .. m-1   (load A[i,k], broadcast,
     *                                multiply by row k of A)
     *----------------------------------------------------------*/
    xorl    %edx, %edx            /* k = 0 */
    .p2align 4
.L_inner_k:
    /* broadcast A[i,k] -> ymm2 */
    vmovsd  (%r8,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* r9 = pointer to row k of A (A + k*m) */
    movq    %r13, %r9
    imulq   %r15, %rdx            /* k*m */
    leaq    (%r9,%rdx,8), %r9     /* r9 = A + k*m*8 */

    /* r10 = pointer to C[i,0] (C + i*n) */
    movq    %r12, %r10
    imulq   %r14, %rax            /* i*n (rax still holds i) */
    leaq    (%r10,%rax,8), %r10   /* r10 = C + i*n*8 */

    /*----------------------------------------------------------
     * Vector loop over j = 0 .. i   (step 4 doubles = 32 bytes)
     *----------------------------------------------------------*/
    xorl    %ecx, %ecx            /* j = 0 */
    .p2align 4
.L_vec_j:
    cmpq    %rax, %rcx            /* j > i ? */
    jg      .L_scalar_tail

    /* load 4 elements of A[k,j] */
    vmovupd (%r9,%rcx,8), %ymm3
    /* load 4 elements of C[i,j] */
    vmovupd (%r10,%rcx,8), %ymm4

    /* ymm3 = alpha * A[i,k] * A[k,j] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3

    /* ymm4 = beta * C[i,j] */
    vmulpd  %ymm1, %ymm4, %ymm4

    /* C[i,j] = alpha*A[i,k]*A[k,j] + beta*C[i,j] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rcx,8)

    addq    $4, %rcx              /* j += 4 */
    jmp     .L_vec_j

    /*----------------------------------------------------------
     * Scalar tail for remaining j ≤ i
     *----------------------------------------------------------*/
    .p2align 4
.L_scalar_tail:
    subq    $4, %rcx              /* back up to last vector start */
    .p2align 4
.L_scalar_j:
    cmpq    %rax, %rcx            /* j > i ? */
    jg      .L_next_k

    /* scalar update */
    vmovsd  (%r9,%rcx,8), %xmm3           /* A[k,j] */
    vmulsd  %xmm2, %xmm3, %xmm3           /* * A[i,k] */
    vmulsd  %xmm0, %xmm3, %xmm3           /* * alpha */

    vmovsd  (%r10,%rcx,8), %xmm4          /* C[i,j] */
    vmulsd  %xmm1, %xmm4, %xmm4           /* * beta  */

    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rcx,8)

    incq    %rcx
    jmp     .L_scalar_j

    /*----------------------------------------------------------
     * Advance k
     *----------------------------------------------------------*/
.L_next_k:
    incq    %rdx                /* k++ */
    cmpq    %r15, %rdx
    jl      .L_inner_k

    /*----------------------------------------------------------
     * Advance i
     *----------------------------------------------------------*/
    incq    %rax                /* i++ */
    cmpq    %r14, %rax
    jl      .L_outer_i

    /*----------------------------------------------------------
     * Epilogue
     *----------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size   syrk, .-syrk
