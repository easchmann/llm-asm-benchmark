.globl trmv
trmv:
    # Arguments:
    # rdi = n (matrix size)
    # rsi = L (pointer to matrix, row-major)
    # rdx = x (pointer to input vector)
    # rcx = y (pointer to output vector)
    #
    # Computes: y[i] = sum(L[i][j] * x[j]) for j=0 to i, for each row i
    
    test %rdi, %rdi              # Check if n <= 0
    jle .Ldone
    
    xor %r8, %r8                 # i = 0 (row counter)
    
.Louter_loop:
    cmp %rdi, %r8                # Check if i >= n
    jge .Ldone
    
    xorpd %xmm0, %xmm0           # sum = 0.0 (double precision accumulator)
    xor %r9, %r9                 # j = 0 (column counter)
    
.Linner_loop:
    cmp %r8, %r9                 # Check if j > i
    jg .Lstore_y
    
    # Calculate offset in matrix L: i*n + j
    mov %r8, %r10                # r10 = i
    imul %rdi, %r10              # r10 = i * n
    add %r9, %r10                # r10 = i*n + j
    
    # Load L[i][j] and x[j], multiply and accumulate
    movsd (%rsi,%r10,8), %xmm1   # xmm1 = L[i][j]
    movsd (%rdx,%r9,8), %xmm2    # xmm2 = x[j]
    mulsd %xmm2, %xmm1           # xmm1 = L[i][j] * x[j]
    addsd %xmm1, %xmm0           # xmm0 += xmm1
    
    inc %r9                       # j++
    jmp .Linner_loop
    
.Lstore_y:
    # Store y[i] = sum
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8                       # i++
    jmp .Louter_loop
    
.Ldone:
    ret
