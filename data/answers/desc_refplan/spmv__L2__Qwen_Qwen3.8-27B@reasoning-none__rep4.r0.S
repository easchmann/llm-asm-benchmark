.text
.globl spmv
.type spmv, @function

spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y is on the stack at 8(%rsp)

    movq 8(%rsp), %r10      # r10 = y
    # rdi = nrows (row counter)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y

row_loop:
    testq %rdi, %rdi
    jle   done

    # Load k = rowptr[i] from rdx
    movq (%rdx), %rax       # k = rowptr[i], rax is in index units (not bytes)
    movq 8(%rdx), %rsi      # end = rowptr[i+1], rsi is in index units

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0

    # Inner loop: while k < end
inner_loop:
    cmpq %rsi, %rax
    jge   store_y

    # r11 = col[k]  (col is an array of long, so byte offset is 8*k)
    leaq (%rcx,%rax,8), %r11   # r11 = &col[k]
    movq (%r11), %r11          # r11 = col[k]

    # xmm1 = val[k]
    leaq (%r8,%rax,8), %rax     # rax = &val[k]
    movsd (%rax), %xmm1         # xmm1 = val[k]

    # xmm1 *= x[col[k]]
    leaq (%r9,%r11,8), %r11     # r11 = &x[col[k]]
    movsd (%r11), %xmm2         # xmm2 = x[col[k]]
    mulsd %xmm2, %xmm1          # xmm1 = val[k] * x[col[k]]

    # sum += product
    addsd %xmm1, %xmm0

    # k++
    addq $1, %rax

    jmp inner_loop

store_y:
    # Store sum to y[i]
    movsd %xmm0, (%r10)

    # Advance pointers: rowptr += 8 (one long), y += 8 (one double)
    addq $8, %rdx
    addq $8, %r10

    # Decrement row counter
    decq %rdi

    jmp row_loop

done:
    ret

.size spmv, .-spmv
