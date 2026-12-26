/*
 * long cholesky(long n, double *A);
 *
 *   %rdi = n  (n >= 1)
 *   %rsi = A  (row-major n x n matrix, modified in place)
 *
 * Returns 0 on success, or j+1 if A[j][j] is not positive after the
 * pivot update for column j (i.e. the matrix is not positive definite).
 *
 * Implementation notes:
 *   - System V AMD64 ABI, GNU assembler, AT&T syntax.
 *   - Only SSE2 instructions used (scalar double); no library calls.
 *   - The floating point operation order is exactly the order of the C
 *     source: every product is formed and subtracted one element at a
 *     time from k = 0 upwards, so the rounding behaviour is identical
 *     to a straightforward compilation of the reference C code.
 */

        .text
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = n                       */
        movq    %rsi, %r14              /* r14 = A                       */
        leaq    (,%r15,8), %r12         /* r12 = n*8 (row stride, bytes) */
        xorl    %r13d, %r13d            /* r13 = j = 0                   */
        movq    %r14, %rbx              /* rbx = &A[j*n]  (row j pointer)*/

/* ---------------------------------------------------------------- */
/*  for (j = 0; j < n; j++)                                         */
/* ---------------------------------------------------------------- */
.Lj_top:
        cmpq    %r15, %r13
        jge     .Lret0

        /* d = A[j*n + j] */
        movsd   (%rbx,%r13,8), %xmm0

        /* for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k]; */
        xorl    %r8d, %r8d              /* k = 0                         */
        cmpq    %r13, %r8
        jge     .Ldiag_done
.Lk1:
        movsd   (%rbx,%r8,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %r8
        cmpq    %r13, %r8
        jl      .Lk1
.Ldiag_done:

        /* if (!(d > 0.0)) return j + 1;                             */
        xorps   %xmm2, %xmm2            /* 0.0                          */
        ucomisd %xmm2, %xmm0            /* cmp d vs 0.0                 */
        jbe     .Lfail                  /* d <= 0.0  or  unordered      */

        /* d = sqrt(d);  A[j*n + j] = d;                             */
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%rbx,%r13,8)

        /* for (i = j + 1; i < n; i++)                               */
        leaq    1(%r13), %r9            /* r9 = i = j + 1               */
        movq    %r9, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %rdx     /* rdx = &A[i*n]                */

/* ---------------------------------------------------------------- */
/*  i loop                                                          */
/* ---------------------------------------------------------------- */
.Li_top:
        cmpq    %r15, %r9
        jge     .Lj_next

        /* s = A[i*n + j] */
        movsd   (%rdx,%r13,8), %xmm1

        /* for (k = 0; k < j; k++) s -= A[i*n+k] * A[j*n+k]; */
        xorl    %r8d, %r8d              /* k = 0                         */
        cmpq    %r13, %r8
        jge     .Lk2_done
.Lk2:
        movsd   (%rdx,%r8,8), %xmm2
        mulsd   (%rbx,%r8,8), %xmm2
        subsd   %xmm2, %xmm1
        incq    %r8
        cmpq    %r13, %r8
        jl      .Lk2
.Lk2_done:

        /* A[i*n + j] = s / d; */
        divsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx,%r13,8)

        addq    %r12, %rdx              /* rowI += n*8                  */
        incq    %r9                     /* i++                          */
        jmp     .Li_top

/* ---------------------------------------------------------------- */
.Lj_next:
        addq    %r12, %rbx              /* rowJ += n*8                  */
        incq    %r13                    /* j++                          */
        jmp     .Lj_top

/* ---------------------------------------------------------------- */
.Lfail:
        leaq    1(%r13), %rax           /* return j + 1                 */
        jmp     .Ldone

.Lret0:
        xorl    %eax, %eax              /* return 0                     */

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
