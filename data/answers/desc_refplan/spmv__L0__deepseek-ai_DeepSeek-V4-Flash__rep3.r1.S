.globl spmv
spmv:
    // Load y from stack (7th argument at 8(%rsp))
    movq 8(%rsp), %r10

    // rdi = nrows (loop counter)
    // rdx = rowptr pointer (advances by 8 each iteration)
    // r10 = y pointer (advances by 8 each iteration)
    // rax = rowptr[i] (start of row)
    // rsi = rowptr[i+1] (end of row)

    testq %rdi, %rdi              // if nrows == 0, skip loop
    jz .Ldone

.Lrow_loop:
    // Load rowptr[i] into rax, rowptr[i+1] into rsi
    movq (%rdx), %rax
    movq 8(%rdx), %rsi

    // sum = 0.0
    xorps %xmm0, %xmm0

    // Check if row is empty
    cmpq %rsi, %rax
    jge .Lstore_row

.Lnnz_loop:
    // r11 = col[k]
    movq (%rcx,%rax,8), %r11     // col + 8*k
    // load val[k] into xmm1
    movsd (%r8,%rax,8), %xmm1    // val + 8*k
    // multiply by x[col[k]]
    mulsd (%r9,%r11,8), %xmm1    // x[col[k]] * val[k]
    // add to sum
    addsd %xmm1, %xmm0           // sum += val[k] * x[col[k]]
    incq %rax
    cmpq %rsi, %rax
    jl .Lnnz_loop

.Lstore_row:
    // Store sum to y[i]
    movsd %xmm0, (%r10)   // y[i] = sum
    addq $8, %rdx         // rowptr++
    addq $8, %r10         // y++
    decq %rdi
    jnz .Lrow_loop

.Ldone:
    ret
