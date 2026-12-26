# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# CSR sparse matrix-vector product. GNU as, AT&T syntax, System V AMD64.

    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Callee-saved registers used: rbx, r12, r13, r14, r15
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # 7th argument (y) is at 8(%rsp) on entry -> 40(%rsp) after 5 pushes
    movq  40(%rsp), %r11        # r11 = y

    # Register map:
    #   rdi = nrows (unchanged row limit)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   rax = row index i
    #   rbx = current nonzero index k
    #   r12 = end index (rowptr[i+1])
    #   r13 = scratch (column index)
    #   r14 = scratch (nonzero count of row)
    #   r15 = unused
    xorl  %eax, %eax            # i = 0

.Lrow_loop:
    movq  (%rdx,%rax,8), %rbx   # k = rowptr[i]
    movq  8(%rdx,%rax,8), %r12  # end = rowptr[i+1]

    pxor  %xmm0, %xmm0          # acc0 = 0.0
    pxor  %xmm2, %xmm2          # acc1 = 0.0

    cmpq  %r12, %rbx
    jae   .Lstore               # empty row -> y[i] = 0.0

    movq  %r12, %r14
    subq  %rbx, %r14            # count = end - k
    testq $1, %r14
    jz    .Lpairs               # even count -> straight to pair loop

    # Odd count: handle one element so the pair loop sees an even count
    movsd (%r8,%rbx,8), %xmm1   # v = val[k]
    movq  (%rcx,%rbx,8), %r13   # j = col[k]
    mulsd (%r9,%r13,8), %xmm1   # v *= x[j]
    addsd %xmm1, %xmm0          # acc0 += v
    incq  %rbx

.Lpairs:
    cmpq  %r12, %rbx
    jae   .Lfinish

.Lpair_loop:
    # Element k
    movsd (%r8,%rbx,8), %xmm1   # v = val[k]
    movq  (%rcx,%rbx,8), %r13   # j = col[k]
    mulsd (%r9,%r13,8), %xmm1   # v *= x[j]
    addsd %xmm1, %xmm0          # acc0 += v
    # Element k+1
    movsd 8(%r8,%rbx,8), %xmm1  # v = val[k+1]
    movq  8(%rcx,%rbx,8), %r13  # j = col[k+1]
    mulsd (%r9,%r13,8), %xmm1   # v *= x[j]
    addsd %xmm1, %xmm2          # acc1 += v

    addq  $2, %rbx
    cmpq  %r12, %rbx
    jb    .Lpair_loop

.Lfinish:
    addsd %xmm2, %xmm0          # acc0 += acc1

.Lstore:
    movsd %xmm0, (%r11,%rax,8)  # y[i] = sum
    incq  %rax
    cmpq  %rdi, %rax
    jb    .Lrow_loop

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
    .size spmv, .-spmv
