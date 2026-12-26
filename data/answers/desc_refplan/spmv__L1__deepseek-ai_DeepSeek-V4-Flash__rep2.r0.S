.globl spmv
spmv:
    // Save the stack-based y pointer
    movq 8(%rsp), %r10    // y is on the stack at rsp+8

    // rdi = nrows (loop counter)
    // rdx = rowptr, r10 = y, r9 = x, r8 = val, rcx = col
    // We will use: rax=k, rsi=end, r11=col_val

.Lrow_loop:
    test %rdi, %rdi
    jz .Ldone

    // Load k = rowptr[i], end = rowptr[i+1]
    movq (%rdx), %rax
    movq 8(%rdx), %rsi

    // sum = 0.0
    xorpd %xmm0, %xmm0

    // Inner loop: while (k < end)
    cmpq %rsi, %rax
    jge .Lstore_row

.Linner_loop:
    // r11 = col[k]
    movq (%rcx,%rax,8), %r11

    // val[k] -> xmm1
    movsd (%r8,%rax,8), %xmm1

    // multiply val[k] * x[col[k]]
    mulsd (%r9,%r11,8), %xmm1

    // add to sum
    addsd %xmm1, %xmm0

    // k++
    incq %rax
    cmpq %rsi, %rax
    jl .Linner_loop

.Lstore_row:
    // store sum to y[i]
    movsd %xmm0, (%r10)

    // advance rowptr, y, decrement row counter
    addq $8, %rdx
    addq $8, %r10
    decq %rdi
    jmp .Lrow_loop

.Ldone:
    ret
