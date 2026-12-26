# ---------------------------------------------------------------------------
# spmv.S -- CSR sparse matrix-vector product  (y = A * x)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 calling convention.
# Uses only SSE2 scalar-double instructions.  The 4x unrolled main loop and
# the 1-element tail loop accumulate in exactly the same order as the
# reference C loop (mul then add, ascending k), so results are bit-identical.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        push    %r15
        mov     16(%rsp), %r15      # r15 = y (7th argument, passed on stack)

        # Register map:
        #   rdi = nrows          rsi = ncols (not needed by the algorithm)
        #   rdx = rowptr         rcx = col
        #   r8  = val            r9  = x
        #   rax = current k (byte offset)   r11 = end offset for this row
        #   r10 = scratch (column index / block limit)
        #   xmm0 = accumulator s, xmm1..xmm4 = products
.Louter:                            # here: rdi = rows left, rdx = &rowptr[i]
        test    %rdi, %rdi
        je      .Ldone
        mov     (%rdx), %rax        # rax = rowptr[i]   (first nonzero index)
        mov     8(%rdx), %r11       # r11 = rowptr[i+1] (one past last index)
        add     $8, %rdx            # advance to next rowptr entry
        shl     $3, %rax            # byte offset of first element
        shl     $3, %r11            # byte offset one past the last element
        xorps   %xmm0, %xmm0        # s = 0.0
        cmp     %r11, %rax
        jae     .Lstore             # empty row: y[i] = 0.0

.Lmain4:                            # main loop: 4 nonzeros per iteration
        lea     32(%rax), %r10
        cmp     %r11, %r10
        jg      .Ltail              # fewer than 4 elements remain
        movsd   (%r8,%rax), %xmm1   # val[k]
        mov     (%rcx,%rax), %r10   # col[k]
        mulsd   (%r9,%r10,8), %xmm1 # * x[col[k]]
        movsd   8(%r8,%rax), %xmm2  # val[k+1]
        mov     8(%rcx,%rax), %r10
        mulsd   8(%r9,%r10,8), %xmm2
        movsd   16(%r8,%rax), %xmm3 # val[k+2]
        mov     16(%rcx,%rax), %r10
        mulsd   16(%r9,%r10,8), %xmm3
        movsd   24(%r8,%rax), %xmm4 # val[k+3]
        mov     24(%rcx,%rax), %r10
        mulsd   24(%r9,%r10,8), %xmm4
        addsd   %xmm1, %xmm0        # s += p0
        addsd   %xmm2, %xmm0        # s += p1
        addsd   %xmm3, %xmm0        # s += p2
        addsd   %xmm4, %xmm0        # s += p3
        add     $32, %rax
        jmp     .Lmain4

.Ltail:                             # 1..3 elements left
        cmp     %r11, %rax
        jae     .Lstore
.Ltail_loop:
        movsd   (%r8,%rax), %xmm1   # val[k]
        mov     (%rcx,%rax), %r10   # col[k]
        mulsd   (%r9,%r10,8), %xmm1 # * x[col[k]]
        addsd   %xmm1, %xmm0        # s += val[k] * x[col[k]]
        add     $8, %rax
        cmp     %r11, %rax
        jb      .Ltail_loop

.Lstore:
        movsd   %xmm0, (%r15)       # y[i] = s
        add     $8, %r15
        dec     %rdi
        jne     .Louter
.Ldone:
        pop     %r15
        ret
        .size   spmv, .-spmv
