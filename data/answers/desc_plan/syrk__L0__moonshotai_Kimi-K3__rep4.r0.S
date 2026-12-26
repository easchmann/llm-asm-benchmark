/* syrk: C[lower] = beta*C[lower] + alpha * A * A^T (lower triangle only)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C is n x n row-major, A is n x m row-major.  Only entries (i,j) with
 * j <= i are modified.  AVX (256-bit) vector path handles j in blocks of
 * 4; scalar AVX tail handles the remaining 0..3 elements.  No FMA is used,
 * so each element observes exactly the same IEEE rounding sequence as the
 * reference loops.
 */
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (,%rdi,8), %r8          /* r8  = 8*n  (C row stride, bytes)   */
    leaq    (,%rsi,8), %r9          /* r9  = 8*m  (A row stride, bytes)   */
    movq    %rdx, %r13              /* r13 = &C[i][0], advances by r8     */
    movq    %rcx, %r14              /* r14 = &A[i][0], advances by r9     */

    /* ymm1 = beta broadcast to four doubles; xmm1 low stays beta      */
    vunpcklpd %xmm1, %xmm1, %xmm1   /* xmm1 = [beta, beta]              */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    xorl    %ebx, %ebx              /* i = 0                            */
.Lrow_test:
    cmpq    %rdi, %rbx
    jge     .Ldone

    leaq    1(%rbx), %rbp           /* rbp = count = i+1                */
    movq    %rbp, %r10
    andq    $-4, %r10               /* r10 = count & -4 (vector bound)  */
    xorl    %eax, %eax              /* j = 0                            */

/* ------------------------------------------------------------------ */
/* Vector path: blocks of 4 columns, j = rax .. rax+3                  */
/* ------------------------------------------------------------------ */
.Lvec_test:
    cmpq    %r10, %rax
    jge     .Ltail_test

    /* acc = beta * C[i][j..j+3]                                        */
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5

    /* r15 = &A[j0][0] (j0 = rax); steps by +8 per k, by r9 per row     */
    imulq   %r9, %rax, %r11
    leaq    (%rcx,%r11), %r15

    xorl    %r12d, %r12d            /* k = 0                            */
.Lkvec:
    /* t = alpha * A[i][k], broadcast to ymm2                           */
    vmovsd  (%r14,%r12,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    /* gather A[j0..j0+3][k] into ymm3                                  */
    vmovsd  (%r15), %xmm3           /* A[j0+0][k]                       */
    vmovhpd (%r15,%r9), %xmm3, %xmm3    /* A[j0+1][k]                  */
    leaq    (%r15,%r9,2), %r11
    vmovsd  (%r11), %xmm4           /* A[j0+2][k]                       */
    vmovhpd (%r11,%r9), %xmm4, %xmm4    /* A[j0+3][k]                  */
    vinsertf128 $1, %xmm4, %ymm3, %ymm3

    vmulpd  %ymm3, %ymm2, %ymm6     /* t * A[j..j+3][k]                 */
    vaddpd  %ymm6, %ymm5, %ymm5

    addq    $8, %r15                /* advance one k                    */
    incq    %r12
    cmpq    %rsi, %r12
    jl      .Lkvec

    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_test

/* ------------------------------------------------------------------ */
/* Scalar tail: remaining count & 3 elements (also whole rows < 4)     */
/* ------------------------------------------------------------------ */
.Ltail_test:
    cmpq    %rbp, %rax
    jge     .Lrow_done

    /* acc = beta * C[i][j]                                             */
    vmovsd  (%r13,%rax,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5

    /* r11 = &A[j][0]                                                   */
    imulq   %r9, %rax, %r11
    addq    %rcx, %r11

    xorl    %r12d, %r12d            /* k = 0                            */
.Lkscalar:
    vmovsd  (%r14,%r12,8), %xmm2    /* A[i][k]                          */
    vmulsd  %xmm0, %xmm2, %xmm2     /* t = alpha * A[i][k]              */
    vmulsd  (%r11,%r12,8), %xmm2, %xmm2 /* t * A[j][k]                  */
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %r12
    cmpq    %rsi, %r12
    jl      .Lkscalar

    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Ltail_test

.Lrow_done:
    addq    %r8, %r13               /* next row of C                    */
    addq    %r9, %r14               /* next row of A                    */
    incq    %rbx
    jmp     .Lrow_test

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
