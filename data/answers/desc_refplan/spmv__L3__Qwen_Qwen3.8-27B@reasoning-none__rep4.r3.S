.text
.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 ABI:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y is at 16(%rsp) on entry (7th argument, after rbp)
    
    # We only use caller-saved registers, so no need to save anything.
    # But we need to preserve rbp? No, rbp is not used by us and we don't touch the stack.
    
    # Load y from stack
    movq    16(%rsp), %r10  # r10 = y
    
    # rdi = nrows (row counter)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y
    
    # We'll use:
    # r11 = current index k
    # r12 = end index (rowptr[i+1])
    # r13 = col[k]
    
    testq   %rdi, %rdi
    je      .Ldone
    
.Louter:
    # rdx points to rowptr[i]
    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx), %r11      # r11 = k = rowptr[i]
    movq    8(%rdx), %r12     # r12 = end = rowptr[i+1]
    
    # Initialize sum to 0.0
    xorps   %xmm0, %xmm0
    
    # Inner loop: while r11 < r12
.Linner:
    cmpq    %r12, %r11
    jae     .Linner_done
    
    # r13 = col[k] = col[r11]
    movq    (%rcx,%r11,8), %r13  # r13 = col[k]
    
    # xmm1 = val[k]
    movsd   (%r8,%r11,8), %xmm1  # xmm1 = val[k]
    
    # xmm2 = x[col[k]]
    movsd   (%r9,%r13,8), %xmm2  # xmm2 = x[col[k]]
    
    # xmm1 = val[k] * x[col[k]]
    mulsd   %xmm2, %xmm1
    
    # xmm0 += xmm1
    addsd   %xmm1, %xmm0
    
    # k++
    incq    %r11
    jmp     .Linner
    
.Linner_done:
    # y[i] = sum (xmm0)
    # r10 points to y[i] currently? Let's track it.
    # Actually, we need to advance r10 (y pointer) and rdx (rowptr pointer) each iteration.
    # But we loaded rowptr[i] and rowptr[i+1] from rdx. After processing, we need to move rdx forward by 8 (one rowptr entry) and r10 forward by 8.
    # Wait, rdx is rowptr, which has nrows+1 entries. For row i, we read rowptr[i] and rowptr[i+1]. 
    # After processing row i, next row is i+1, so we need rowptr[i+1] and rowptr[i+2].
    # So rdx should advance by 8 each row.
    # r10 (y) should advance by 8 each row.
    
    movsd   %xmm0, (%r10)
    
    # Advance pointers
    addq    $8, %rdx    # next rowptr entry
    addq    $8, %r10    # next y entry
    
    # Decrement row counter
    decq    %rdi
    jne     .Louter
    
.Ldone:
    ret
.size spmv, .-spmv
