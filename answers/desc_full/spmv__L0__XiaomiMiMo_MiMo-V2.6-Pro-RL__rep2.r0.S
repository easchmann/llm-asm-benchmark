#
# void spmv(long nrows, long ncols,
#           const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
# System V AMD64 argument registers:
#   %rdi      nrows
#   %rsi      ncols          (not needed for the computation)
#   %rdx      rowptr         (nrows+1 longs)
#   %rcx      col            (nnz longs)
#   %r8       val            (nnz doubles)
#   %r9       x              (ncols doubles)
#   8(%rsp)   y              (nrows doubles, output only)
#
# The reduction for each row is performed exactly in the order of the
# original C loop and with a separate multiply and add (no FMA), so the
# results are bit-for-bit identical to the reference implementation.
#
# Registers:
#   %rdi  rows left
#   %rsi  y cursor
#   %rdx  rowptr cursor (points at rowptr[i+1] during the row body)
#   %rcx  col base, %r8 val base, %r9 x base  (constant for the whole call)
#   %rax  k (element index) / scratch
#   %r10  end of row (rowptr[i+1]) / scratch
#   %r11  column index / scratch
#   %xmm0 running sum s, %xmm1 scratch
#

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:

        movq    8(%rsp), %rsi         # y output cursor
        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lrow:
        movq    (%rdx), %rax          # k   = rowptr[i]
        addq    $8, %rdx              # now %rdx -> &rowptr[i+1]
        movq    (%rdx), %r10          # kend = rowptr[i+1]
        xorpd   %xmm0, %xmm0          # s = 0.0
        cmpq    %r10, %rax
        jge     .Lstore               # empty row: y[i] = 0.0

        # ---------------------------------------------------------------
        # Software prefetching of x[col[k .. kend-1]]: the indirect accesses
        # are random and dominate the cost, so pull them in before starting
        # the accumulation.  Only done for rows with a few nonzeros so tiny
        # rows pay no extra work.
        # ---------------------------------------------------------------
        movq    %r10, %r11
        subq    %rax, %r11            # n = number of nonzeros in this row
        cmpq    $8, %r11
        jl      .Lrestore
        leaq    (%rcx,%rax,8), %rax   # pointer to col[k]
.Lpref:
        movq    (%rax), %r10          # column index
        prefetcht0 (%r9,%r10,8)       # fetch x[col[]]
        addq    $8, %rax
        decq    %r11
        jnz     .Lpref

.Lrestore:
        movq    -8(%rdx), %rax        # k    = rowptr[i]
        movq    (%rdx), %r10          # kend = rowptr[i+1]

        # ---------------------------------------------------------------
        # Accumulate y[i] = sum( val[k] * x[col[k]] ), strictly in order.
        # Two elements per iteration to amortize the loop overhead.
        # ---------------------------------------------------------------
        leaq    1(%rax), %r11
        cmpq    %r10, %r11
        jge     .Ltail                # fewer than 2 elements left

        .p2align 4
.Lloop2:
        movq    (%rcx,%rax,8), %r11   # col[k]
        movsd   (%r8,%rax,8), %xmm1   # val[k]
        mulsd   (%r9,%r11,8), %xmm1   # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0          # s += ...

        movq    8(%rcx,%rax,8), %r11  # col[k+1]
        movsd   8(%r8,%rax,8), %xmm1  # val[k+1]
        mulsd   (%r9,%r11,8), %xmm1   # val[k+1] * x[col[k+1]]
        addsd   %xmm1, %xmm0          # s += ...

        addq    $2, %rax
        leaq    1(%rax), %r11
        cmpq    %r10, %r11            # continue while k+1 < kend
        jl      .Lloop2

.Ltail:                             # 0 or 1 element left
        cmpq    %r10, %rax
        jge     .Lstore
        movq    (%rcx,%rax,8), %r11
        movsd   (%r8,%rax,8), %xmm1
        mulsd   (%r9,%r11,8), %xmm1
        addsd   %xmm1, %xmm0

.Lstore:
        movsd   %xmm0, (%rsi)         # y[i] = s
        addq    $8, %rsi
        decq    %rdi
        jg      .Lrow                 # next row

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
