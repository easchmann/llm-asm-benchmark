.text
.globl trmm
trmm:
    # Arguments (System V AMD64 ABI):
    # rdi = m (long)
    # rsi = n (long)
    # xmm0 = alpha (double)
    # rdx = A (const double *)
    # rcx = B (double *)
    
    # Outer loop: for each row i of B
    xorq %r9, %r9               # i = 0
.loop_i:
    cmpq %rdi, %r9              # i < m?
    jge .done
    
    # Middle loop: for each column j of B
    xorq %r10, %r10             # j = 0
.loop_j:
    cmpq %rsi, %r10             # j < n?
    jge .next_i
    
    # Inner loop: compute sum over k from i+1 to m-1
    xorpd %xmm1, %xmm1          # sum = 0.0
    
    movq %r9, %r11
    addq $1, %r11               # k = i + 1
.loop_k:
    cmpq %rdi, %r11             # k < m?
    jge .end_k
    
    # Load A[k][i]
    movq %r11, %rax
    imulq %rdi, %rax            # rax = k * m
    addq %r9, %rax              # rax = k * m + i
    movsd (%rdx,%rax,8), %xmm2  # xmm2 = A[k][i]
    
    # Load B[k][j]
    movq %r11, %rax
    imulq %rsi, %rax            # rax = k * n
    addq %r10, %rax             # rax = k * n + j
    movsd (%rcx,%rax,8), %xmm3  # xmm3 = B[k][j]
    
    # sum += A[k][i] * B[k][j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r11
    jmp .loop_k
    
.end_k:
    # Calculate index for B[i][j]
    movq %r9, %rax
    imulq %rsi, %rax            # rax = i * n
    addq %r10, %rax             # rax = i * n + j
    
    # Load B[i][j]
    movsd (%rcx,%rax,8), %xmm2
    
    # Compute B[i][j] + sum
    addsd %xmm2, %xmm1
    
    # Multiply by alpha
    mulsd %xmm0, %xmm1
    
    # Store result back to B[i][j]
    movsd %xmm1, (%rcx,%rax,8)
    
    # Next column
    incq %r10
    jmp .loop_j
    
.next_i:
    # Next row
    incq %r9
    jmp .loop_i
    
.done:
    ret
