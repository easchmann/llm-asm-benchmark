/*
 *  long lu(long n, double *A, long *ipiv);
 *
 *  In-place Gaussian elimination with partial pivoting:
 *
 *          P * A = L * U
 *
 *  L  : unit lower triangular        (strict lower part of A on return)
 *  U  : upper triangular             (upper part + diagonal of A on return)
 *  P  : the row interchanges k <-> ipiv[k], k = 0 .. n-1, applied in that
 *       order to the whole rows (all n columns) of A.
 *
 *  ipiv[k] = smallest i >= k with |A^(k)[i][k]| = max_{i' >= k} |A^(k)[i'][k]|
 *  (A^(k) = matrix after k elimination steps).
 *
 *  If that pivot is zero (then the whole subcolumn is zero) step k performs
 *  no interchange and no division and the elimination goes on with column
 *  k+1.  Returns the 1-based index of the first zero-pivoted column, or 0.
 *
 *  x86-64, System V ABI, GNU assembler (AT&T syntax).
 *  SSE2 only (so it runs on *every* x86-64 CPU); no calls at all.
 */

        .text
        .p2align 4
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = n                    */
        movq    %rsi, %r14              /* r14 = A                    */
        movq    %rdx, %r13              /* r13 = ipiv                 */
        xorl    %ebx, %ebx              /* rbx = result (0 = none)    */
        leaq    0(,%rdi,8), %r9         /* r9  = 8*n  (row stride)    */
        movq    %rsi, %r8               /* r8  = &A[k][k]             */
        xorq    %r12, %r12              /* r12 = k = 0                */

/* ===================  loop over columns k = 0 .. n-1  =================== */
.Lk_loop:

        /* ---- 1) p = smallest argmax_{i>=k} |A[i][k]| ---- */
        movupd  .Labs(%rip), %xmm4      /* xmm4 = |x| mask            */
        movq    %r8,  %rsi              /* rsi  = &A[i][k]            */
        movq    %r12, %r11              /* r11  = i                   */
        movsd   (%rsi), %xmm2
        andpd   %xmm4, %xmm2
        movaps  %xmm2, %xmm1            /* xmm1 = max = |A[k][k]|     */
        movq    %r12, %r10              /* r10  = p = k               */
        movq    %r15, %rcx
        subq    %r12, %rcx
        decq    %rcx                    /* rcx = n-k-1                */
        jz      .Lsearch_done
.Lsearch_loop:
        addq    %r9, %rsi
        incq    %r11
        movsd   (%rsi), %xmm2
        andpd   %xmm4, %xmm2
        comisd  %xmm1, %xmm2            /* |A[i][k]| ? max            */
        jbe     .Lsearch_next           /* strict > keeps smallest i  */
        movaps  %xmm2, %xmm1
        movq    %r11, %r10
.Lsearch_next:
        decq    %rcx
        jnz     .Lsearch_loop
.Lsearch_done:
        movq    %r10, (%r13,%r12,8)     /* ipiv[k] = p                */

        /* ---- 2) zero pivot ? ---- */
        xorpd   %xmm5, %xmm5            /* 0.0                        */
        comisd  %xmm5, %xmm1            /* max ? 0  (ZF iff max==0)   */
        jne     .Lpivot_ok
        testq   %rbx, %rbx              /* first zero pivot only      */
        jne     .Lnext_k
        leaq    1(%r12), %rbx           /* result = k+1               */
        jmp     .Lnext_k

.Lpivot_ok:

        /* ---- 3) interchange rows k and p (all n columns) ---- */
        cmpq    %r10, %r12
        je      .Lswapped
        movq    %r12, %rdi
        imulq   %r9,  %rdi
        addq    %r14, %rdi              /* rdi = &A[k][0]             */
        movq    %r10, %rsi
        imulq   %r9,  %rsi
        addq    %r14, %rsi              /* rsi = &A[p][0]             */
        movq    %r15, %rcx
        shrq    $1,   %rcx              /* n/2 pairs                  */
        jz      .Lswap_tail
.Lswap_vec:
        movupd  (%rdi), %xmm0
        movupd  (%rsi), %xmm1
        movupd  %xmm1, (%rdi)
        movupd  %xmm0, (%rsi)
        addq    $16, %rdi
        addq    $16, %rsi
        decq    %rcx
        jnz     .Lswap_vec
.Lswap_tail:
        testb   $1, %r15b               /* odd n -> one element left  */
        jz      .Lswapped
        movsd   (%rdi), %xmm0
        movsd   (%rsi), %xmm1
        movsd   %xmm1, (%rdi)
        movsd   %xmm0, (%rsi)
.Lswapped:

        /* ---- 4) multipliers:  A[i][k] /= A[k][k],  i > k ---- */
        movsd   (%r8), %xmm3            /* pivot = A[k][k] (after swap)*/
        movq    %r8, %rdi
        addq    %r9, %rdi               /* rdi = &A[k+1][k]           */
        movq    %r15, %rcx
        subq    %r12, %rcx
        decq    %rcx                    /* n-k-1                      */
        jz      .Lupdate
.Ldiv_loop:
        movsd   (%rdi), %xmm0
        divsd   %xmm3, %xmm0            /* correctly rounded, like C  */
        movsd   %xmm0, (%rdi)
        addq    %r9, %rdi
        decq    %rcx
        jnz     .Ldiv_loop

        /* ---- 5) A[i][j] -= A[i][k] * A[k][j],  i > k, j > k ---- */
.Lupdate:
        movq    %r15, %rax
        subq    %r12, %rax
        decq    %rax                    /* rax = n-k-1 (rows)         */
        jz      .Lnext_k
        movq    %rax, %rdx
        shrq    $1,   %rdx              /* rdx = pairs per row        */
        movq    %r8,  %rsi
        addq    %r9,  %rsi              /* rsi = &A[k+1][k]           */
        leaq    8(%r8), %r10            /* r10 = &A[k][k+1]           */
.Lrow_loop:
        movsd   (%rsi), %xmm2
        unpcklpd %xmm2, %xmm2           /* xmm2 = {l,l} = A[i][k]     */
        leaq    8(%rsi), %rdi           /* rdi = &A[i][k+1]           */
        movq    %r10, %r11              /* r11 = &A[k][k+1]           */
        movq    %rdx, %rcx
        testq   %rcx, %rcx
        jz      .Lupd_tail
.Lupd_pair:
        movupd  (%rdi), %xmm0
        movupd  (%r11), %xmm1
        mulpd   %xmm2, %xmm1            /* l * U[k][j..]              */
        subpd   %xmm1, %xmm0            /* A - l*U (two roundings)    */
        movupd  %xmm0, (%rdi)
        addq    $16, %rdi
        addq    $16, %r11
        decq    %rcx
        jnz     .Lupd_pair
.Lupd_tail:
        movq    %r15, %rcx
        subq    %r12, %rcx
        decq    %rcx                    /* n-k-1                      */
        testb   $1, %cl                 /* odd -> one column left     */
        jz      .Lrow_next
        movsd   (%r11), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   (%rdi), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdi)
.Lrow_next:
        addq    %r9, %rsi
        decq    %rax
        jnz     .Lrow_loop

        /* ---- next column ---- */
.Lnext_k:
        leaq    8(%r8,%r9), %r8         /* &A[k][k] -> &A[k+1][k+1]   */
        incq    %r12
        cmpq    %r15, %r12
        jb      .Lk_loop

        movq    %rbx, %rax              /* return value               */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .p2align 4
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
