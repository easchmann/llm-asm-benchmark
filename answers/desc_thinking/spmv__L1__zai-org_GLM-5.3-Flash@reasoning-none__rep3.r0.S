/*
 * spmv.S -- sparse matrix (CSR) times dense vector:  y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.  Leaf function:
 * no calls, only SSE2 scalar-double arithmetic.
 *
 * Argument locations on entry:
 *      rdi = nrows        rsi = ncols       rdx = rowptr      rcx = col
 *      r8  = val          r9  = x           8(%rsp) = y       (7th argument)
 *
 * Internal registers:
 *      rbx = y write pointer                      (callee-saved)
 *      r12 = rowptr[i], start index of row i      (callee-saved)
 *      r13 = k, element index within row i        (callee-saved)
 *      rsi, rax, r10, r11 = scratch (ncols is unused, so rsi is free)
 *      xmm0, xmm1 = two partial row sums; xmm2, xmm3 = temporaries
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx                    /* save callee-saved registers */
        pushq   %r12
        pushq   %r13
        movq    32(%rsp), %rbx          /* y: was at 8(%rsp) on entry, now rsp+32 */

        movq    (%rdx), %r12            /* r12 = rowptr[0] = start of row 0 */

        testq   %rdi, %rdi              /* nrows == 0?  (be safe) */
        jz      .Ldone

.Lrow:                                  /* ================= row i ================= */
        movq    8(%rdx), %rsi           /* rsi = rowptr[i+1] = end of row i */
        cmpq    %rsi, %r12
        jge     .Lempty                 /* start >= end: row has no entries */

        movq    %r12, %r13              /* r13 = k = start */
        xorpd   %xmm0, %xmm0            /* acc0 = 0.0 */
        xorpd   %xmm1, %xmm1            /* acc1 = 0.0 */
        leaq    -2(%rsi), %rax          /* rax = end-2: start index of last pair */
        cmpq    %rax, %r13
        jg      .Ltail                  /* fewer than two elements left */

.Lpair:                                 /* ---------- two elements per pass ---------- */
        movq    (%rcx,%r13,8), %r10     /* r10 = col[k]   (long index) */
        movq    8(%rcx,%r13,8), %r11    /* r11 = col[k+1] (long index) */
        movsd   (%r8,%r13,8), %xmm2     /* xmm2 = val[k] */
        movsd   8(%r8,%r13,8), %xmm3    /* xmm3 = val[k+1] */
        addq    $2, %r13
        mulsd   (%r9,%r10,8), %xmm2     /* xmm2 *= x[col[k]] */
        mulsd   (%r9,%r11,8), %xmm3     /* xmm3 *= x[col[k+1]] */
        addsd   %xmm2, %xmm0            /* acc0 += product */
        addsd   %xmm3, %xmm1            /* acc1 += product */
        cmpq    %rax, %r13
        jle     .Lpair                  /* still <= end-2: next pair */

.Ltail:                                 /* ---------- at most one element left ---------- */
        cmpq    %rsi, %r13
        jae     .Lstore                 /* k >= end: whole row accumulated */
        movq    (%rcx,%r13,8), %r10     /* r10 = col[k] */
        movsd   (%r8,%r13,8), %xmm2     /* xmm2 = val[k] */
        mulsd   (%r9,%r10,8), %xmm2     /* xmm2 *= x[col[k]] */
        addsd   %xmm2, %xmm0
        addq    $1, %r13
        jmp     .Ltail

.Lstore:
        addsd   %xmm1, %xmm0            /* merge the two partial sums */
        movsd   %xmm0, (%rbx)           /* y[i] = row sum */
        jmp     .Lnext

.Lempty:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%rbx)           /* y[i] = 0.0 for an empty row */

.Lnext:                                 /* ================ advance ================ */
        addq    $8, %rbx                /* next element of y */
        addq    $8, %rdx                /* rowptr pointer now at rowptr[i+1] */
        movq    %rsi, %r12              /* next row starts at rowptr[i+1] */
        subq    $1, %rdi
        jnz     .Lrow

.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
