/*
 * spmv -- sparse matrix-vector product (matrix in CSR format).
 *
 *   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     8(%rsp) at entry = y   (-> 16(%rbp) after prologue)
 *
 * The accumulation is carried out in strictly increasing k order with a
 * separate multiply and add (no FMA), so the results are bit-identical to
 * the reference C loop.  Only SSE2 is used, so no CPU-id checks are needed.
 *
 * Register allocation:
 *   rdi = nrows                     r12 = y base
 *   rsi = row counter i             r10 = k (current nonzero)
 *   rdx = rowptr base               r11 = end = rowptr[i+1]
 *   rcx = col base                  r13,r14,r15,rbx = column indices
 *   r8  = val base                  rax = remaining count
 *   r9  = x base                    xmm0 = row accumulator s
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    16(%rbp), %r12        /* r12 = y                     */
        xorq    %rsi, %rsi            /* rsi = i (ncols unused)      */

        .p2align 4
.Lrows:
        cmpq    %rdi, %rsi            /* i < nrows ?                 */
        jge     .Ldone

        movq    (%rdx,%rsi,8), %r10   /* k   = rowptr[i]             */
        movq    8(%rdx,%rsi,8), %r11  /* end = rowptr[i+1]           */
        pxor    %xmm0, %xmm0          /* s = 0.0                     */
        cmpq    %r11, %r10
        jge     .Lstore               /* empty row                    */

        movq    %r11, %rax
        subq    %r10, %rax            /* n = end - k > 0              */
        cmpq    $8, %rax
        jl      .Ltail4

        .p2align 4
.Lbig:
        /* ---- nonzeros k .. k+3 ---- */
        movq    (%rcx,%r10,8), %r13
        movq    8(%rcx,%r10,8), %r14
        movq    16(%rcx,%r10,8), %r15
        movq    24(%rcx,%r10,8), %rbx
        movsd   (%r8,%r10,8), %xmm1
        movsd   8(%r8,%r10,8), %xmm2
        movsd   16(%r8,%r10,8), %xmm3
        movsd   24(%r8,%r10,8), %xmm4
        mulsd   (%r9,%r13,8), %xmm1
        mulsd   (%r9,%r14,8), %xmm2
        mulsd   (%r9,%r15,8), %xmm3
        mulsd   (%r9,%rbx,8), %xmm4
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0

        /* ---- nonzeros k+4 .. k+7 ---- */
        movq    32(%rcx,%r10,8), %r13
        movq    40(%rcx,%r10,8), %r14
        movq    48(%rcx,%r10,8), %r15
        movq    56(%rcx,%r10,8), %rbx
        movsd   32(%r8,%r10,8), %xmm1
        movsd   40(%r8,%r10,8), %xmm2
        movsd   48(%r8,%r10,8), %xmm3
        movsd   56(%r8,%r10,8), %xmm4
        mulsd   (%r9,%r13,8), %xmm1
        mulsd   (%r9,%r14,8), %xmm2
        mulsd   (%r9,%r15,8), %xmm3
        mulsd   (%r9,%rbx,8), %xmm4
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0

        addq    $8, %r10
        movq    %r11, %rax
        subq    %r10, %rax
        cmpq    $8, %rax
        jge     .Lbig

.Ltail4:
        movq    %r11, %rax
        subq    %r10, %rax
        cmpq    $4, %rax
        jl      .Ltail2
        movq    (%rcx,%r10,8), %r13
        movq    8(%rcx,%r10,8), %r14
        movq    16(%rcx,%r10,8), %r15
        movq    24(%rcx,%r10,8), %rbx
        movsd   (%r8,%r10,8), %xmm1
        movsd   8(%r8,%r10,8), %xmm2
        movsd   16(%r8,%r10,8), %xmm3
        movsd   24(%r8,%r10,8), %xmm4
        mulsd   (%r9,%r13,8), %xmm1
        mulsd   (%r9,%r14,8), %xmm2
        mulsd   (%r9,%r15,8), %xmm3
        mulsd   (%r9,%rbx,8), %xmm4
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0
        addq    $4, %r10

.Ltail2:
        movq    %r11, %rax
        subq    %r10, %rax
        cmpq    $2, %rax
        jl      .Lone
        movq    (%rcx,%r10,8), %r13
        movq    8(%rcx,%r10,8), %r14
        movsd   (%r8,%r10,8), %xmm1
        movsd   8(%r8,%r10,8), %xmm2
        mulsd   (%r9,%r13,8), %xmm1
        mulsd   (%r9,%r14,8), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addq    $2, %r10

        .p2align 4
.Lone:
        cmpq    %r11, %r10
        jge     .Lstore
        movq    (%rcx,%r10,8), %r13
        movsd   (%r8,%r10,8), %xmm1
        mulsd   (%r9,%r13,8), %xmm1
        addsd   %xmm1, %xmm0
        addq    $1, %r10
        jmp     .Lone

.Lstore:
        movsd   %xmm0, (%r12,%rsi,8)  /* y[i] = s                    */
        incq    %rsi
        jmp     .Lrows

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
