.global atax
.text
atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8 = y
    # r9 = tmp
    
    # Initialize y to all zeros
    xorq %r10, %r10          # index for y
    
.init_y_loop:
    cmpq %rsi, %r10
    jge .init_y_done
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r8,%r10,8)
    addq $1, %r10
    jmp .init_y_loop
    
.init_y_done:
    # Main loop: for each row i
    xorq %r10, %r10          # i = 0
    
.row_loop:
    cmpq %rdi, %r10
    jge .done
    
    # Compute tmp[i] = sum over j of A[i][j] * x[j]
    pxor %xmm0, %xmm0       # accumulator for tmp[i]
    xorq %r11, %r11         # j = 0
    
.tmp_loop:
    cmpq %rsi, %r11
    jge .tmp_done
    
    # Load A[i*n + j] where offset is i*n*8 + j*8
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd (%rdx,%rax,8), %xmm1
    
    # Load x[j]
    movsd (%rcx,%r11,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $1, %r11
    jmp .tmp_loop
    
.tmp_done:
    # Store tmp[i]
    movsd %xmm0, (%r9,%r10,8)
    
    # Inner loop: for each column j, update y[j]
    xorq %r11, %r11         # j = 0
    
.col_loop:
    cmpq %rsi, %r11
    jge .col_loop_done
    
    # Load A[i*n + j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd (%rdx,%rax,8), %xmm1
    
    # Load tmp[i]
    movsd (%r9,%r10,8), %xmm2
    
    # Multiply
    mulsd %xmm2, %xmm1
    
    # Load y[j] and add
    movsd (%r8,%r11,8), %xmm3
    addsd %xmm1, %xmm3
    
    # Store y[j]
    movsd %xmm3, (%r8,%r11,8)
    
    addq $1, %r11
    jmp .col_loop
    
.col_loop_done:
    addq $1, %r10
    jmp .row_loop
    
.done:
    ret
