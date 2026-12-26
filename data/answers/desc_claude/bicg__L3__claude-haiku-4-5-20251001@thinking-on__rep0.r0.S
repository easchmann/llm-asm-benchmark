.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Load 7th argument (r pointer)
    movq 48(%rsp), %r14
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0
    xorq %r10, %r10
.s_init_loop:
    cmpq %rdi, %r10
    jge .s_init_done
    movsd %xmm0, (%rcx, %r10, 8)
    addq $1, %r10
    jmp .s_init_loop
    
.s_init_done:
    
    # Compute s = A^T * r
    # s[j] = sum_i A[i*m + j] * r[i]
    xorq %r10, %r10  # i = 0
.s_i_loop:
    cmpq %rsi, %r10
    jge .s_done
    
    # Load r[i]
    movsd (%r14, %r10, 8), %xmm1
    
    xorq %r11, %r11  # j = 0
.s_j_loop:
    cmpq %rdi, %r11
    jge .s_i_next
    
    # A[i*m + j]
    movq %r10, %r12
    imulq %rdi, %r12
    addq %r11, %r12
    movsd (%rdx, %r12, 8), %xmm2
    
    # s[j] += A[i*m+j] * r[i]
    mulsd %xmm1, %xmm2
    movsd (%rcx, %r11, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rcx, %r11, 8)
    
    addq $1, %r11
    jmp .s_j_loop
    
.s_i_next:
    addq $1, %r10
    jmp .s_i_loop
    
.s_done:
    
    # Compute q = A * p
    # q[i] = sum_j A[i*m + j] * p[j]
    xorq %r10, %r10  # i = 0
.q_i_loop:
    cmpq %rsi, %r10
    jge .q_done
    
    # Initialize accumulator
    xorpd %xmm0, %xmm0
    
    xorq %r11, %r11  # j = 0
.q_j_loop:
    cmpq %rdi, %r11
    jge .q_i_next
    
    # A[i*m + j]
    movq %r10, %r12
    imulq %rdi, %r12
    addq %r11, %r12
    movsd (%rdx, %r12, 8), %xmm1
    
    # Load p[j]
    movsd (%r9, %r11, 8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $1, %r11
    jmp .q_j_loop
    
.q_i_next:
    # Store q[i]
    movsd %xmm0, (%r8, %r10, 8)
    
    addq $1, %r10
    jmp .q_i_loop
    
.q_done:
    
    # Restore registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
