.globl atax
atax:
    # rdi = m (rows), rsi = n (cols)
    # rdx = A (matrix), rcx = x (input), r8 = y (output), r9 = tmp
    
    # Initialize y to zeros
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.L_init_y:
    cmpq %rsi, %rax
    jge .L_init_y_done
    movsd %xmm0, (%r8,%rax,8)
    addq $1, %rax
    jmp .L_init_y
    
.L_init_y_done:
    # Main loop over rows i
    xorq %r10, %r10
    
.L_loop_i:
    cmpq %rdi, %r10
    jge .L_loop_i_done
    
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    xorpd %xmm1, %xmm1
    xorq %r11, %r11
    
.L_loop_j_tmp:
    cmpq %rsi, %r11
    jge .L_loop_j_tmp_done
    
    # Calculate index i*n + j
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    
    # Load A[i*n+j] and x[j], multiply and accumulate
    movsd (%rdx,%rax,8), %xmm2
    movsd (%rcx,%r11,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    addq $1, %r11
    jmp .L_loop_j_tmp
    
.L_loop_j_tmp_done:
    # Store tmp[i]
    movsd %xmm1, (%r9,%r10,8)
    
    # Update y[j] += A[i][j] * tmp[i] for all j
    xorq %r11, %r11
    
.L_loop_j_y:
    cmpq %rsi, %r11
    jge .L_loop_j_y_done
    
    # Calculate index i*n + j
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    
    # Load A[i][j], multiply by tmp[i]
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Load y[j], add, and store back
    movsd (%r8,%r11,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8,%r11,8)
    
    addq $1, %r11
    jmp .L_loop_j_y
    
.L_loop_j_y_done:
    addq $1, %r10
    jmp .L_loop_i
    
.L_loop_i_done:
    ret
