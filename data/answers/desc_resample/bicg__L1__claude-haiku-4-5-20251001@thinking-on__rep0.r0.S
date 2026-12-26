.globl bicg
bicg:
    # Arguments (System V AMD64):
    # rdi = m (number of columns)
    # rsi = n (number of rows)
    # rdx = A (pointer to matrix, row-major)
    # rcx = s (pointer to output vector, m elements)
    # r8  = q (pointer to output vector, n elements)
    # r9  = p (pointer to input vector, m elements)
    # 8(%rsp) = r (pointer to input vector, n elements)
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.init_s:
    cmpq %rdi, %rax
    jge .init_s_done
    movsd %xmm0, (%rcx, %rax, 8)
    incq %rax
    jmp .init_s
    
.init_s_done:
    # Main loop over rows (i from 0 to n-1)
    xorq %r11, %r11
    
.row_loop:
    cmpq %rsi, %r11
    jge .done
    
    # Compute q[i] = sum of A[i][j] * p[j] for j in 0..m-1
    xorpd %xmm1, %xmm1
    xorq %rax, %rax
    
.inner_loop_q:
    cmpq %rdi, %rax
    jge .inner_loop_q_done
    
    # Compute element index: i*m + j
    movq %r11, %r10
    imulq %rdi, %r10
    addq %rax, %r10
    
    # Load A[i*m + j] and p[j]
    movsd (%rdx, %r10, 8), %xmm0
    movsd (%r9, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    incq %rax
    jmp .inner_loop_q
    
.inner_loop_q_done:
    # Store q[i]
    movsd %xmm1, (%r8, %r11, 8)
    
    # Load r[i]
    movq 8(%rsp), %r10
    movsd (%r10, %r11, 8), %xmm0
    
    # Update s: s[j] += r[i] * A[i][j]
    xorq %rax, %rax
    
.inner_loop_s:
    cmpq %rdi, %rax
    jge .inner_loop_s_done
    
    # Compute element index: i*m + j
    movq %r11, %r10
    imulq %rdi, %r10
    addq %rax, %r10
    
    # Load A[i*m + j] and s[j]
    movsd (%rdx, %r10, 8), %xmm2
    movsd (%rcx, %rax, 8), %xmm3
    
    # Compute r[i] * A[i][j]
    movsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    
    # Add to s[j]
    addsd %xmm1, %xmm3
    movsd %xmm3, (%rcx, %rax, 8)
    
    incq %rax
    jmp .inner_loop_s
    
.inner_loop_s_done:
    incq %r11
    jmp .row_loop
    
.done:
    ret
