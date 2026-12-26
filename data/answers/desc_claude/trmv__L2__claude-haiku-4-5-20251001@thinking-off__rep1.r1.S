.globl trmv
.align 16
trmv:
    # Arguments (System V AMD64 ABI):
    # rdi = n (matrix dimension)
    # rsi = L (pointer to lower triangular matrix)
    # rdx = x (pointer to input vector)
    # rcx = y (pointer to output vector)
    
    # We need to compute y = L * x
    # where L is lower triangular (n x n)
    # y[i] = sum(L[i,j] * x[j]) for j = 0..i
    
    cmp $0, %rdi           # Check if n <= 0
    jle .Lreturn
    
    xor %r8, %r8           # r8 = i (row counter)
    
.Louter_loop:
    cmp %r8, %rdi          # if i >= n, done
    jle .Lreturn
    
    # Process row i
    # y[i] = L[i,0]*x[0] + L[i,1]*x[1] + ... + L[i,i]*x[i]
    
    xorpd %xmm0, %xmm0     # xmm0 = accumulator (0.0)
    xor %r9, %r9           # r9 = j (column counter)
    
.Linner_loop:
    cmp %r9, %r8           # Compare j (r9) with i (r8)
    jle .Linner_loop_body  # if j <= i, execute body
    jmp .Lstore_result     # else done with row
    
.Linner_loop_body:
    # Load L[i,j] = L[i*n + j]
    mov %r8, %r10
    imul %rdi, %r10        # r10 = i*n
    add %r9, %r10          # r10 = i*n + j
    
    movsd (%rsi,%r10,8), %xmm1  # xmm1 = L[i,j]
    movsd (%rdx,%r9,8), %xmm2   # xmm2 = x[j]
    
    mulsd %xmm2, %xmm1     # xmm1 = L[i,j] * x[j]
    addsd %xmm1, %xmm0     # xmm0 += L[i,j] * x[j]
    
    inc %r9                # j++
    jmp .Linner_loop
    
.Lstore_result:
    # Store y[i] = xmm0
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8                # i++
    jmp .Louter_loop
    
.Lreturn:
    ret
