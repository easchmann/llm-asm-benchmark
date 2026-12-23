.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (const double *)
    # rdx = B (const double *)
    # rcx = tmp (double *)
    # r8 = x (const double *)
    # r9 = y (double *)
    
    test rdi, rdi
    jle .Lend
    
    xor r10, r10         # i = 0
    
.Lloop_i:
    cmp r10, rdi
    jge .Lend
    
    # Initialize accumulators for tmp[i] and y[i]
    xorpd xmm2, xmm2    # xmm2 = 0.0 (accumulate tmp[i])
    xorpd xmm3, xmm3    # xmm3 = 0.0 (accumulate y[i])
    
    xor r11, r11         # j = 0
    
.Lloop_j:
    cmp r11, rdi
    jge .Linner_end
    
    # Compute linear index: i*n + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load elements: A[i*n+j], B[i*n+j], x[j]
    movsd (%rsi,%rax,8), xmm4   # xmm4 = A[i*n+j]
    movsd (%rdx,%rax,8), xmm5   # xmm5 = B[i*n+j]
    movsd (%r8,%r11,8), xmm6    # xmm6 = x[j]
    
    # Accumulate: tmp[i] += A[i*n+j] * x[j]
    mulsd xmm6, xmm4            # xmm4 = A[i*n+j] * x[j]
    addsd xmm4, xmm2            # xmm2 += xmm4
    
    # Accumulate: y[i] += B[i*n+j] * x[j]
    mulsd xmm6, xmm5            # xmm5 = B[i*n+j] * x[j]
    addsd xmm5, xmm3            # xmm3 += xmm5
    
    inc r11
    jmp .Lloop_j
    
.Linner_end:
    # Compute: y[i] = alpha * tmp[i] + beta * y[i]
    movsd xmm2, xmm4            # xmm4 = tmp[i]
    movsd xmm3, xmm5            # xmm5 = y[i]
    
    mulsd xmm0, xmm4            # xmm4 = tmp[i] * alpha
    mulsd xmm1, xmm5            # xmm5 = y[i] * beta
    
    addsd xmm5, xmm4            # xmm4 = alpha*tmp[i] + beta*y[i]
    
    # Store results
    movsd xmm2, (%rcx,%r10,8)   # tmp[i]
    movsd xmm4, (%r9,%r10,8)    # y[i]
    
    inc r10
    jmp .Lloop_i
    
.Lend:
    ret
