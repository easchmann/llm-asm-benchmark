/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Computes y = A*x for a sparse matrix A stored in CSR format:
 *   rowptr has nrows+1 entries, the nonzeros of row i are at
 *   rowptr[i] .. rowptr[i+1]-1 of col/val.  Rows may be empty.
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     7th argument y is at 8(%rsp) on entry.
 *
 * Implementation notes:
 *  - only SSE2 is used, so it runs on every x86-64 CPU (no AVX/FMA needed);
 *  - all 128-bit memory accesses use unaligned forms (MOVUPD, and MOVSD/
 *    MOVHPD for the gather of x), therefore no alignment of val is required
 *    and no element outside a row is ever read;
 *  - the inner loop works on two nonzeros at a time:
 *        xmm_hi_lo = (x[col[k]], x[col[k+1]])      (MOVSD + MOVHPD)
 *        packed    = (val[k],   val[k+1]  )        (one 128-bit load)
 *        acc      += packed * xmm_hi_lo
 *    processing 8 nonzeros per iteration into 4 independent accumulators
 *    (xmm0..xmm3) in order to hide the latency of the random load from x and
 *    to keep many accesses in flight.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbp                    /* rbp := y                  */
        pushq   %rbx                    /* rbx := &rowptr[nrows]     */

        movq    24(%rsp), %rbp          /* 7th argument (y)          */
        leaq    (%rdx,%rdi,8), %rbx     /* end of rowptr             */
        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lrow:
        pxor    %xmm0, %xmm0            /* reset per-row accumulators */
        pxor    %xmm1, %xmm1
        pxor    %xmm2, %xmm2
        pxor    %xmm3, %xmm3

        movq    (%rdx), %r10            /* k = rowptr[i]             */
        movq    8(%rdx), %r11           /* kend = rowptr[i+1]        */
        addq    $8, %rdx
        subq    %r10, %r11              /* nnz of this row           */
        jz      .Lstore                  /* empty row -> store 0.0    */

        cmpq    $8, %r11
        jb      .Ltail

        .p2align 4
.Lblk8:                                 /* 8 nonzeros per iteration */
        movq    (%rcx,%r10,8), %rax     /* col[k]                    */
        movq    8(%rcx,%r10,8), %rdi    /* col[k+1]                  */
        movsd   (%r9,%rax,8), %xmm4     /* x[col[k]]                 */
        movhpd  (%r9,%rdi,8), %xmm4     /* x[col[k+1]]               */
        movupd  (%r8,%r10,8), %xmm5     /* val[k], val[k+1]          */
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm0

        movq    16(%rcx,%r10,8), %rax
        movq    24(%rcx,%r10,8), %rdi
        movsd   (%r9,%rax,8), %xmm4
        movhpd  (%r9,%rdi,8), %xmm4
        movupd  16(%r8,%r10,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm1

        movq    32(%rcx,%r10,8), %rax
        movq    40(%rcx,%r10,8), %rdi
        movsd   (%r9,%rax,8), %xmm4
        movhpd  (%r9,%rdi,8), %xmm4
        movupd  32(%r8,%r10,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm2

        movq    48(%rcx,%r10,8), %rax
        movq    56(%rcx,%r10,8), %rdi
        movsd   (%r9,%rax,8), %xmm4
        movhpd  (%r9,%rdi,8), %xmm4
        movupd  48(%r8,%r10,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm3

        addq    $8, %r10
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Lblk8

.Ltail:                                 /* 1 .. 7 nonzeros left      */
        cmpq    $2, %r11
        jb      .Lodd
.Lblk2:
        movq    (%rcx,%r10,8), %rax
        movq    8(%rcx,%r10,8), %rdi
        movsd   (%r9,%rax,8), %xmm4
        movhpd  (%r9,%rdi,8), %xmm4
        movupd  (%r8,%r10,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm0
        addq    $2, %r10
        subq    $2, %r11
        cmpq    $2, %r11
        jae     .Lblk2
.Lodd:                                  /* at most one nonzero left  */
        testq   %r11, %r11
        jz      .Lstore
        movq    (%rcx,%r10,8), %rax
        movsd   (%r9,%rax,8), %xmm4
        mulsd   (%r8,%r10,8), %xmm4     /* upper lane stays zero     */
        addsd   %xmm4, %xmm0

.Lstore:                                /* horizontal reduction of   */
        addpd   %xmm1, %xmm0            /* the 8 (or fewer) partial  */
        addpd   %xmm2, %xmm3            /* sums and store y[i]       */
        addpd   %xmm3, %xmm0
        movhlps %xmm0, %xmm3
        addsd   %xmm3, %xmm0
        movsd   %xmm0, (%rbp)
        addq    $8, %rbp

        cmpq    %rbx, %rdx
        jb      .Lrow

.Ldone:
        popq    %rbx
        popq    %rbp
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
