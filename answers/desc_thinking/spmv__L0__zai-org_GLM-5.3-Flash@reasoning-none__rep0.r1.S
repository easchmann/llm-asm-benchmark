# ---------------------------------------------------------------------------
# spmv.S -- CSR sparse matrix--vector product:  y = A * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
# Scalar SSE2 arithmetic, 4x unrolled inner accumulation + scalar tail.
# Within each row the sum is accumulated in ascending k order with one
# multiply and one add per element, matching the reference C loop exactly.
#
# No callee-saved register is touched and there are no stack modifications:
# the 7th argument (y) is read once at entry from 8(%rsp), where the first
# stack argument is guaranteed to sit (above the return address).  It is
# kept in %rsi, repurposing the no-longer-needed ncols argument register.
#
# Register usage (all caller-saved):
#   rdi = rows remaining      rdx = &rowptr[i]      rsi = &y[i]
#   rcx = col                 r8  = val             r9  = x
#   rax = k*8 (byte offset)   r11 = row end byte offset   r10 = scratch
#   xmm0 = row accumulator s, xmm1..xmm4 = per-element products
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        mov     8(%rsp), %rsi       # rsi = y   (7th argument, on the stack;
                                    #  ncols in rsi is not needed anymore)

.Louter:                            # rdi = rows left, rdx = &rowptr[i]
        test    %rdi, %rdi
        je      .Ldone
        mov     (%rdx), %rax        # rax = rowptr[i]    (first nonzero index)
        mov     8(%rdx), %r11       # r11 = rowptr[i+1]  (one past last index)
        add     $8, %rdx            # point at rowptr[i+1] for the next row
        shl     $3, %rax            # -> byte offset into col[]/val[]
        shl     $3, %r11            # -> one-past-the-end byte offset
        xorps   %xmm0, %xmm0        # s = 0.0
        cmp     %r11, %rax
        jae     .Lstore             # empty row -> y[i] = 0.0

.Lmain4:                            # main loop: 4 nonzeros per iteration
        lea     32(%rax), %r10      # lookahead offset for 4 elements
        cmp     %r11, %r10
        ja      .Ltail              # fewer than 4 remain -> tail
        movsd   (%r8,%rax), %xmm1   # val[k]
        mov     (%rcx,%rax), %r10   # col[k]
        mulsd   (%r9,%r10,8), %xmm1 #    * x[col[k]]
        movsd   8(%r8,%rax), %xmm2  # val[k+1]
        mov     8(%rcx,%rax), %r10
        mulsd   8(%r9,%r10,8), %xmm2
        movsd   16(%r8,%rax), %xmm3 # val[k+2]
        mov     16(%rcx,%rax), %r10
        mulsd   16(%r9,%r10,8), %xmm3
        movsd   24(%r8,%rax), %xmm4 # val[k+3]
        mov     24(%rcx,%rax), %r10
        mulsd   24(%r9,%r10,8), %xmm4
        addsd   %xmm1, %xmm0        # s += val[k]   * x[col[k]]
        addsd   %xmm2, %xmm0        # s += val[k+1] * x[col[k+1]]
        addsd   %xmm3, %xmm0        # s += val[k+2] * x[col[k+2]]
        addsd   %xmm4, %xmm0        # s += val[k+3] * x[col[k+3]]
        add     $32, %rax
        jmp     .Lmain4

.Ltail:                             # 1..3 elements left
        cmp     %r11, %rax
        jae     .Lstore             # (defensive: also covers 0 remaining)
.Ltail_loop:
        movsd   (%r8,%rax), %xmm1   # val[k]
        mov     (%rcx,%rax), %r10   # col[k]
        mulsd   (%r9,%r10,8), %xmm1 #    * x[col[k]]
        addsd   %xmm1, %xmm0        # s += val[k] * x[col[k]]
        add     $8, %rax
        cmp     %r11, %rax
        jb      .Ltail_loop

.Lstore:
        movsd   %xmm0, (%rsi)       # y[i] = s
        add     $8, %rsi            # advance to next y element
        sub     $1, %rdi
        jne     .Louter
.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
