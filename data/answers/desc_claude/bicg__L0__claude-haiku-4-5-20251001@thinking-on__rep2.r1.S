.globl bicg
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    
    # Get r pointer from stack
    movq 16(%rbp), %r10
    
    # Initialize s[0..m-1] = 0.0
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
    
.init_s:
    cmpq %rdi, %rax
    jge .init_done
    movsd %xmm0, (%rcx,%rax,8)
    incq %rax
    jmp .init_s
    
.init_done:
    # Main loop over rows: i from 0 to n-1
    xorq %r11, %r11
    
.row_loop:
    cmpq %rsi, %r11
    jge .row_done
    
    # Initialize q[i] = 0.0
    movsd %xmm0, (%r8,%r11,8)
    
    # Inner loop over columns: j from 0 to m-1
    xorq %rax, %rax
    
.col_loop:
    cmpq %rdi, %rax
    jge .col_done
    
    # Calculate A index: i*m + j
    movq %r11, %r12
    imulq %rdi, %r12
    addq %rax, %r12
    
    # Load A[i*m + j]
    movsd (%rdx,%r12,8), %xmm1
    
    # Load r[i]
    movsd (%r10,%r11,8), %xmm2
    
    # Load p[j]
    movsd (%r9,%rax,8), %xmm3
    
    # s[j] += r[i] * A[i*m + j]
    mulsd %xmm1, %xmm2
    movsd (%rcx,%rax,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    
    # q[i] += A[i*m + j] * p[j]
    movsd (%r8,%r11,8), %xmm5
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm5
    movsd %xmm5, (%r8,%r11,8)
    
    incq %rax
    jmp .col_loop
    
.col_done:
    incq %r11
    jmp .row_loop
    
.row_done:
    popq %r12
    popq %rbp
    ret
