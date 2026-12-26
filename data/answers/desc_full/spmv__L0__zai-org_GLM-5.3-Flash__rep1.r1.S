# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows
#   rsi = ncols          (not needed by the algorithm)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y (seventh argument, first stack argument)
#
# Register usage inside the routine:
#   r10 = nrows (saved)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   rbx = row index i
#   rbp = output pointer y
#   r12 = k (current nonzero index)
#   r13 = rowptr[i+1] (end of current row)
#   rax, rsi = scratch

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13

        mov     %rdi, %r10              # r10 = nrows
        mov     40(%rsp), %rbp          # y = original rsp + 8 (+ 32 pushed)
        xor     %ebx, %ebx              # i = 0

.Louter:
        mov     (%rdx,%rbx,8), %r12     # k = rowptr[i]
        mov     8(%rdx,%rbx,8), %r13    # end = rowptr[i+1]
        xorps   %xmm0, %xmm0            # s = 0.0

        # If the row has at least 4 remaining nonzeros, run the unrolled loop.
        mov     %r13, %rax
        sub     %r12, %rax              # count = end - k
        cmp     $4, %rax
        jb      .Lscalar

.Lquad:
        # element 0
        mov     (%rcx,%r12,8), %rsi     # col[k]
        movsd   (%r9,%rsi,8), %xmm1     # x[col[k]]
        movsd   (%r8,%r12,8), %xmm2     # val[k]
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0            # s += val[k]*x[col[k]]

        # element 1
        lea     1(%r12), %rsi
        mov     (%rcx,%rsi,8), %rax
        movsd   (%r9,%rax,8), %xmm1
        movsd   (%r8,%rsi,8), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        # element 2
        lea     2(%r12), %rsi
        mov     (%rcx,%rsi,8), %rax
        movsd   (%r9,%rax,8), %xmm1
        movsd   (%r8,%rsi,8), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        # element 3
        lea     3(%r12), %rsi
        mov     (%rcx,%rsi,8), %rax
        movsd   (%r9,%rax,8), %xmm1
        movsd   (%r8,%rsi,8), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        add     $4, %r12
        # Continue the quad loop only if at least 4 elements remain.
        mov     %r13, %rax
        sub     %r12, %rax
        cmp     $4, %rax
        jae     .Lquad

.Lscalar:
        cmp     %r13, %r12              # k < rowptr[i+1] ?
        jae     .Lstore
        mov     (%rcx,%r12,8), %rax     # col[k]
        movsd   (%r9,%rax,8), %xmm1     # x[col[k]]
        movsd   (%r8,%r12,8), %xmm2     # val[k]
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0            # s += val[k]*x[col[k]]
        inc     %r12
        jmp     .Lscalar

.Lstore:
        movsd   %xmm0, (%rbp)           # y[i] = s
        add     $8, %rbp
        inc     %rbx
        cmp     %r10, %rbx
        jb      .Louter

        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   spmv, .-spmv
