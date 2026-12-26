.globl spmv
spmv:
    # Load y pointer from stack (7th arg)
    movq  8(%rsp), %r10

    # Loop over rows
    testq %rdi, %rdi
    jle   .Ldone        # if nrows <= 0, return

.Lrow_loop:
    # rax = k = rowptr[i]
    movq  (%rdx), %rax
    # rsi = end = rowptr[i+1]
    movq  8(%rdx), %rsi

    # xmm0 = 0.0 (row sum)
    xorpd %xmm0, %xmm0

    # Inner loop: while (k < end)
    cmpq  %rsi, %rax
    jge   .Lstore_row   # if k >= end, skip inner loop

.Lcol_loop:
    # r11 = col[k]
    movq  (%rcx,%rax,8), %r11
    # xmm1 = val[k] * x[col[k]]
    movsd (%r8,%rax,8), %xmm1
    mulsd (%r9,%r11,8), %xmm1
    # sum += xmm1
    addsd %xmm1, %xmm0
    # k++
    incq  %rax
    cmpq  %rsi, %rax
    jl    .Lcol_loop

.Lstore_row:
    # y[i] = sum
    movsd %xmm0, (%r10)
    # advance rowptr, y pointers
    addq  $8, %rdx
    addq  $8, %r10
    # decrement row counter
    decq  %rdi
    jg    .Lrow_loop

.Ldone:
    ret
