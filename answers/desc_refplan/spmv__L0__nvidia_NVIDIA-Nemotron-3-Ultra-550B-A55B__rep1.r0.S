.text
.global spmv
.type spmv, @function

spmv:
    # Load y (7th argument) from stack
    movq 8(%rsp), %r10

    # rdi = nrows (counter)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y

    testq %rdi, %rdi
    jle .Lreturn

.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx), %rax         # k = rowptr[i]
    movq 8(%rdx), %rsi        # end = rowptr[i+1]

    # Initialize sum to 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    cmpq %rax, %rsi
    je .Lstore_sum            # empty row: k == end

.Linner_loop:
    # r11 = col[k]
    movq (%rcx, %rax, 8), %r11

    # xmm1 = val[k]
    vmovsd (%r8, %rax, 8), %xmm1

    # xmm1 *= x[col[k]]
    vmulsd (%r9, %r11, 8), %xmm1, %xmm1

    # sum += xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rax
    cmpq %rax, %rsi
    jne .Linner_loop

.Lstore_sum:
    # Store sum to y[i]
    vmovsd %xmm0, (%r10)

    # Advance to next row
    addq $8, %rdx
    addq $8, %r10
    decq %rdi
    jne .Louter_loop

.Lreturn:
    ret

.size spmv, .-spmv
