# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64 ABI:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val,
#   r9 = x, 8(%rsp) = y
#
# Plain SSE2 (no AVX required, so it runs anywhere):
# * short rows (< 8 nonzeros) are accumulated sequentially in one accumulator,
#   exactly as the reference loop;
# * longer rows use a 4-fold unrolled inner loop with four independent
#   accumulators, which removes the latency chain of the running sum and
#   keeps several cache misses on x in flight; the partial sums are combined
#   at the end of the row.

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           # r10 = y
        pushq   %rbx                    # scratch register for column indices

.Lrow:
        movq    (%rdx), %rax            # k = rowptr[i]
        movq    8(%rdx), %r11           # kend = rowptr[i+1]
        addq    $8, %rdx                # next rowptr entry

        pxor    %xmm0, %xmm0            # s = 0.0
        movq    %r11, %rsi
        subq    %rax, %rsi              # n = kend - k
        jle     .Lstore                 # empty row -> store 0.0

        cmpq    $8, %rsi
        jb      .Ltail                  # short row: plain sequential sum

        pxor    %xmm2, %xmm2            # four independent partial sums
        pxor    %xmm4, %xmm4
        pxor    %xmm6, %xmm6
        andq    $-4, %rsi               # n rounded down to a multiple of 4
        addq    %rax, %rsi              # end of the unrolled part

.Lwide:
        movq    (%rcx,%rax,8), %rbx
        movsd   (%r8,%rax,8), %xmm1
        mulsd   (%r9,%rbx,8), %xmm1
        addsd   %xmm1, %xmm0

        movq    8(%rcx,%rax,8), %rbx
        movsd   8(%r8,%rax,8), %xmm1
        mulsd   (%r9,%rbx,8), %xmm1
        addsd   %xmm1, %xmm2

        movq    16(%rcx,%rax,8), %rbx
        movsd   16(%r8,%rax,8), %xmm1
        mulsd   (%r9,%rbx,8), %xmm1
        addsd   %xmm1, %xmm4

        movq    24(%rcx,%rax,8), %rbx
        movsd   24(%r8,%rax,8), %xmm1
        mulsd   (%r9,%rbx,8), %xmm1
        addsd   %xmm1, %xmm6

        addq    $4, %rax
        cmpq    %rsi, %rax
        jb      .Lwide

        addsd   %xmm2, %xmm0            # combine the partial sums
        addsd   %xmm4, %xmm0
        addsd   %xmm6, %xmm0

        cmpq    %r11, %rax
        jae     .Lstore                 # no remainder

.Ltail:
        movq    (%rcx,%rax,8), %rbx
        movsd   (%r8,%rax,8), %xmm1
        mulsd   (%r9,%rbx,8), %xmm1
        addsd   %xmm1, %xmm0
        addq    $1, %rax
        cmpq    %r11, %rax
        jb      .Ltail

.Lstore:
        movsd   %xmm0, (%r10)           # y[i] = s
        addq    $8, %r10
        decq    %rdi
        jne     .Lrow

        popq    %rbx
        ret

        .size   spmv, .-spmv
