.globl atax
atax:
    # Arguments (System V x86-64 calling convention):
    # rdi = m (number of rows)
    # rsi = n (number of columns)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (n elements)
    # r8 = y (n elements, output)
    # r9 = tmp (m elements, scratch)
    
    pushq %r12
    
    movq %r9, %r12  # r12 = tmp pointer
    
    # Initialize y to 0
    xorq %r10, %r10  # j = 0
    pxor %xmm0, %xmm0  # xmm0 = 0.0
    
init_y:
    cmpq %rsi, %r10
    jge init_y_done
    movsd %xmm0, (%r8,%r10,8)
    addq $1, %r10
    jmp init_y
    
init_y_done:
    
    # Main loop: for i from 0 to m-1
    xorq %r10, %r10  # i = 0
    
row_loop:
    cmpq %rdi, %r10
    jge row_loop_done
    
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    pxor %xmm0, %xmm0  # sum = 0.0
    xorq %r11, %r11  # j = 0
    
sum_loop:
    cmpq %rsi, %r11
    jge sum_done
    
    # Compute offset for A[i*n + j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    
    movsd (%rdx,%rax,8), %xmm1  # A[i][j]
    movsd (%rcx,%r11,8), %xmm2  # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $1, %r11
    jmp sum_loop
    
sum_done:
    # Store tmp[i]
    movsd %xmm0, (%r12,%r10,8)
    
    # Update y: for each column j, y[j] += A[i][j] * tmp[i]
    xorq %r11, %r11  # j = 0
    
update_loop:
    cmpq %rsi, %r11
    jge update_done
    
    # Compute offset for A[i*n + j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    
    movsd (%rdx,%rax,8), %xmm1   # A[i][j]
    movsd (%r12,%r10,8), %xmm2   # tmp[i]
    mulsd %xmm2, %xmm1
    movsd (%r8,%r11,8), %xmm3    # y[j]
    addsd %xmm1, %xmm3
    movsd %xmm3, (%r8,%r11,8)
    
    addq $1, %r11
    jmp update_loop
    
update_done:
    
    addq $1, %r10
    jmp row_loop
    
row_loop_done:
    
    popq %r12
    ret
