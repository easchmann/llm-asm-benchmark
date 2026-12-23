/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * CSR SpMV:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * System V AMD64 ABI:
 *      rdi = nrows               rsi = ncols (not needed)
 *      rdx = rowptr              rcx = col
 *      r8  = val                 r9  = x
 *      8(%rsp) (at entry) = y
 *
 * Registers used:
 *      r10 = k (position in col/val), rax = remaining elements in row,
 *      rsi = column index scratch,    r11 = y
 *      xmm0..xmm3 = four independent partial sums,
 *      xmm4..xmm7 = scratch
 *
 * No stack frame and no callee-saved registers are touched; the 7th argument
 * is read straight from 8(%rsp) at function entry (before any call happens).
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r11            /* r11 = y */
        testq   %rdi, %rdi               /* nrows > 0 (guaranteed, but safe) */
        jle     .Ldone

        .p2align 4
.Lrow:
        movq    (%rdx), %r10             /* k    = rowptr[i]     */
        movq    8(%rdx), %rax            /* kend = rowptr[i+1]   */
        addq    $8, %rdx                 /* advance rowptr ptr   */
        subq    %r10, %rax               /* n = kend - k         */
        jle     .Lempty                  /* empty row -> y[i] = 0 */

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        cmpq    $4, %rax
        jl      .Llt4

        .p2align 4
.Lloop4:
        /* --- 4 nonzeros per iteration, 4 independent chains --- */
        movq    (%rcx,%r10,8), %rsi
        movsd   (%r8,%r10,8), %xmm4
        mulsd   (%r9,%rsi,8), %xmm4
        addsd   %xmm4, %xmm0

        movq    8(%rcx,%r10,8), %rsi
        movsd   8(%r8,%r10,8), %xmm5
        mulsd   (%r9,%rsi,8), %xmm5
        addsd   %xmm5, %xmm1

        movq    16(%rcx,%r10,8), %rsi
        movsd   16(%r8,%r10,8), %xmm6
        mulsd   (%r9,%rsi,8), %xmm6
        addsd   %xmm6, %xmm2

        movq    24(%rcx,%r10,8), %rsi
        movsd   24(%r8,%r10,8), %xmm7
        mulsd   (%r9,%rsi,8), %xmm7
        addsd   %xmm7, %xmm3

        addq    $4, %r10
        subq    $4, %rax
        cmpq    $4, %rax
        jge     .Lloop4

.Llt4:
        /* remainder: 2 or 3 elements */
        cmpq    $2, %rax
        jl      .Ltail1

        movq    (%rcx,%r10,8), %rsi
        movsd   (%r8,%r10,8), %xmm4
        mulsd   (%r9,%rsi,8), %xmm4
        addsd   %xmm4, %xmm0

        movq    8(%rcx,%r10,8), %rsi
        movsd   8(%r8,%r10,8), %xmm5
        mulsd   (%r9,%rsi,8), %xmm5
        addsd   %xmm5, %xmm1

        addq    $2, %r10
        subq    $2, %rax

.Ltail1:
        /* remainder: a single trailing element */
        testq   %rax, %rax
        jle     .Lsum

        movq    (%rcx,%r10,8), %rsi
        movsd   (%r8,%r10,8), %xmm4
        mulsd   (%r9,%rsi,8), %xmm4
        addsd   %xmm4, %xmm0

.Lsum:
        /* combine the four partial sums */
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r11)
        jmp     .Lnext

.Lempty:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r11)

.Lnext:
        addq    $8, %r11                 /* y++ */
        decq    %rdi                     /* one more row done */
        jne     .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
