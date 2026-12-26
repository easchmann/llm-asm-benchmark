.globl trmv
.text
trmv:
    # rdi = n
    # rsi = L (lower triangular matrix, row-major)
    # rdx = x (input vector)
    # rcx = y (output vector)
    
    test %rdi, %rdi
    jle .Ldone
    
    xor %r8, %r8        # i = 0 (row counter)
    
.Lrow_loop:
    cmp %r8, %rdi
    jge .Ldone
    
    xorpd %xmm0, %xmm0  # sum = 0.0
    
    # Calculate starting index for row i: i*n
    mov %r8, %r10
    imul %rdi, %r10     # r10 = i*n
    
    xor %r9, %r9        # j = 0 (column counter)
    
.Lcol_loop:
    cmp %r9, %r8        # if j > i, done with this row
    jg .Lcol_done
    
    # Compute index i*n + j for element L[i,j]
    mov %r10, %rax
    add %r9, %rax       # rax = i*n + j
    
    # Load L[i,j] and x[j]
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%r9,8), %xmm2
    
    # Multiply and accumulate: sum += L[i,j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .Lcol_loop
    
.Lcol_done:
    # Store y[i] = sum
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8
    jmp .Lrow_loop
    
.Ldone:
    ret
