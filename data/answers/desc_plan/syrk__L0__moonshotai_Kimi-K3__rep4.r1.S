/* syrk: C[lower] = beta*C[lower] + alpha * A * A^T  (lower triangle only)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C is n x n row-major, A is n x m row-major.  Only entries (i,j) with
 * j <= i are modified.
 *
 * Instruction set: SSE2 only (safe on every x86-64 CPU).  The vector
 * path handles j in blocks of 2; the scalar path handles the remaining
 * 0..1 element (and whole rows with i < 1... i.e. count < 2).  No FMA
 * and no reassociation inside an element, so each element observes the
 * exact same IEEE rounding sequence as the reference code:
 *   C = beta*C, then for k ascending:
 *   C += (alpha*A[i][k]) * A[j][k].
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

    leaq    (,%rdi,8), %r8          /* r8  = 8*n  (C row stride, bytes)     */
    leaq    (,%rsi,8), %r9          /* r9  = 8*m  (A row stride, bytes)     */
    movq    %rdx, %r13              /* r13 = &C[i][0], advances by r8       */
    movq    %rcx, %r14              /* r14 = &A[i][0], advances by r9       */

    unpcklpd %xmm1, %xmm1           /* xmm1 = [beta, beta]; low still beta  */

    xorl    %ebx, %ebx              /* i = 0                                */
.Lrow_test:
    cmpq    %rdi, %rbx
    jge     .Ldone

    leaq    1(%rbx), %rbp           /* rbp = count = i+1                    */
    movq    %rbp, %r10
    andq    $-2, %r10               /* r10 = count & -2 (vector bound)      */
    xorl    %eax, %eax              /* j = 0                                */

/* ------------------------------------------------------------------ */
/* Vector path: blocks of 2 columns, j = rax, rax+1                    */
/* ------------------------------------------------------------------ */
.Lvec_test:
    cmpq    %r10, %rax
    jge     .Ltail_test

    /* acc = beta * C[i][j..j+1]                                          */
    movupd  (%r13,%rax,8), %xmm5
    mulpd   %xmm1, %xmm5

    /* r15 = &A[j0][0] (j0 = rax); steps +8 per k, r9 per row             */
    imulq   %r9, %rax, %r11
    leaq    (%rcx,%r11), %r15

    xorl    %r12d, %r12d            /* k = 0                                */
.Lkvec:
    /* t = alpha * A[i][k], broadcast to both halves of xmm2              */
    movsd   (%r14,%r12,8), %xmm2
    mulsd   %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2           /* xmm2 = [t, t]                        */

    /* gather A[j0][k], A[j0+1][k] into xmm3                              */
    movsd   (%r15), %xmm3           /* A[j0][k]                             */
    movhpd  (%r15,%r9), %xmm3       /* A[j0+1][k]                           */

    mulpd   %xmm3, %xmm2            /* [t*A[j0][k], t*A[j0+1][k]]           */
    addpd   %xmm2, %xmm5

    addq    $8, %r15                /* advance one k                        */
    incq    %r12
    cmpq    %rsi, %r12
    jl      .Lkvec

    movupd  %xmm5, (%r13,%rax,8)
    addq    $2, %rax
    jmp     .Lvec_test

/* ------------------------------------------------------------------ */
/* Scalar: the odd element when count is odd (also rows with count<2)  */
/* ------------------------------------------------------------------ */
.Ltail_test:
    cmpq    %rbp, %rax
    jge     .Lrow_done

    /* acc = beta * C[i][j]                                               */
    movsd   (%r13,%rax,8), %xmm5
    mulsd   %xmm1, %xmm5

    /* r11 = &A[j][0]                                                     */
    imulq   %r9, %rax, %r11
    addq    %rcx, %r11

    xorl    %r12d, %r12d            /* k = 0                                */
.Lkscalar:
    movsd   (%r14,%r12,8), %xmm2    /* A[i][k]                              */
    mulsd   %xmm0, %xmm2            /* t = alpha * A[i][k]                  */
    mulsd   (%r11,%r12,8), %xmm2    /* t * A[j][k]                          */
    addsd   %xmm2, %xmm5
    incq    %r12
    cmpq    %rsi, %r12
    jl      .Lkscalar

    movsd   %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Ltail_test

.Lrow_done:
    addq    %r8, %r13               /* next row of C                        */
    addq    %r9, %r14               /* next row of A                        */
    incq    %rbx
    jmp     .Lrow_test

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
