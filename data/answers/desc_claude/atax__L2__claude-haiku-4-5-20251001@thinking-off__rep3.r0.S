.globl atax

atax:
    # rdi = m, rsi = n
    # rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # First compute tmp = A * x (m-vector)
    # tmp[i] = sum of A[i*n + j] * x[j] for j in 0..n-1
    
    xorq %rax, %rax         # i = 0
    
.L_compute_tmp:
    cmpq %rax, %rdi         # if i >= m, done with tmp
    jge .L_tmp_done
    
    # Compute tmp[i]
    xorpd %xmm0, %xmm0     # accumulator = 0.0
    xorq %r10, %r10        # j = 0
    
.L_tmp_inner:
    cmpq %r10, %rsi         # if j >= n, done with tmp[i]
    jle .L_tmp_inner_done
    
    # Load A[i*n + j]
    movq %rax, %r11
    imulq %rsi, %r11        # r11 = i*n
    addq %r10, %r11         # r11 = i*n + j
    movsd (%rdx,%r11,8), %xmm1  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd (%rcx,%r10,8), %xmm2  # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .L_tmp_inner
    
.L_tmp_inner_done:
    # Store tmp[i]
    movsd %xmm0, (%r9,%rax,8)
    
    incq %rax
    jmp .L_compute_tmp
    
.L_tmp_done:
    # Now compute y = A^T * tmp (n-vector)
    # y[j] = sum of A[i*n + j] * tmp[i] for i in 0..m-1
    
    xorq %rax, %rax         # j = 0
    
.L_compute_y:
    cmpq %rax, %rsi         # if j >= n, done with y
    jge .L_y_done
    
    # Compute y[j]
    xorpd %xmm0, %xmm0     # accumulator = 0.0
    xorq %r10, %r10        # i = 0
    
.L_y_inner:
    cmpq %r10, %rdi         # if i >= m, done with y[j]
    jge .L_y_inner_done
    
    # Load A[i*n + j]
    movq %r10, %r11
    imulq %rsi, %r11        # r11 = i*n
    addq %rax, %r11         # r11 = i*n + j
    movsd (%rdx,%r11,8), %xmm1  # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd (%r9,%r10,8), %xmm2  # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .L_y_inner
    
.L_y_inner_done:
    # Store y[j]
    movsd %xmm0, (%r8,%rax,8)
    
    incq %rax
    jmp .L_compute_y
    
.L_y_done:
    ret
