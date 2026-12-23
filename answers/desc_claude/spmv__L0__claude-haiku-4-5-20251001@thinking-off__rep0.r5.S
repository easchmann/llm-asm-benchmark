.globl spmv
.text
spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x, 8(%rsp) = y
    
    movq 8(%rsp), %r10       # r10 = y
    testq %rdi, %rdi
    jle .Lend
    
    xorq %r11, %r11          # r11 = i (current row)
    
.Lrow_loop:
    cmpq %rdi, %r11
    jge .Lend
    
    # rax = rowptr[i], rsi = rowptr[i+1]
    movq (%rdx,%r11,8), %rax
    movq 8(%rdx,%r11,8), %rsi
    
    xorpd %xmm0, %xmm0       # sum = 0.0
    
    cmpq %rsi, %rax
    jge .Lrow_end
    
.Lnnz_loop:
    cmpq %rsi, %rax
    jge .Lrow_end
    
    movq (%rcx,%rax,8), %r12  # col[k] in r12
    movsd (%r8,%rax,8), %xmm1 # val[k] in xmm1
    movsd (%r9,%r12,8), %xmm2 # x[col[k]] in xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    jmp .Lnnz_loop
    
.Lrow_end:
    movsd %xmm0, (%r10,%r11,8)
    incq %r11
    jmp .Lrow_loop
    
.Lend:
    ret
