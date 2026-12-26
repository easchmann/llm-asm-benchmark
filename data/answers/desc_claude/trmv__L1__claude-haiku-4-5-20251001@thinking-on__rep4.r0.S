.text
.globl trmv
trmv:
    # rdi = n
    # rsi = L (pointer to matrix, row-major)
    # rdx = x (pointer to input vector)
    # rcx = y (pointer to output vector)
    
    # Handle n <= 0
    cmp $0, %rdi
    jle .done
    
    xor %r8, %r8        # i = 0
    
.loop_i:
    cmp %r8, %rdi       # if i >= n, exit outer loop
    jle .done
    
    # Initialize sum for y[i]
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0.0
    
    # Precompute i*n for inner loop
    mov %r8, %rax
    imul %rdi, %rax     # rax = i*n
    
    xor %r9, %r9        # j = 0
    
.loop_j:
    cmp %r9, %r8        # if j > i, exit inner loop
    jl .loop_j_done
    
    # Compute offset for L[i][j] = L[i*n + j]
    mov %rax, %r10
    add %r9, %r10       # r10 = i*n + j
    
    # Load L[i*n+j] and x[j]
    vmovsd (%rsi,%r10,8), %xmm1    # xmm1 = L[i*n+j]
    vmovsd (%rdx,%r9,8), %xmm2     # xmm2 = x[j]
    
    # Accumulate: sum += L[i*n+j] * x[j]
    vmulsd %xmm2, %xmm1, %xmm1     # xmm1 = xmm1 * xmm2
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0 = xmm0 + xmm1
    
    inc %r9
    jmp .loop_j
    
.loop_j_done:
    # Store result y[i]
    vmovsd %xmm0, (%rcx,%r8,8)
    
    inc %r8
    jmp .loop_i
    
.done:
    ret
