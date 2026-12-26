.globl bicg

bicg:
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq 24(%rsp), %rax      # rax = r (7th argument on stack)
    
    # Compute q = A * p
    xorq %r10, %r10          # i = 0
    
.loop_q:
    cmpq %r13, %r10
    jge .done_q
    
    movq %r10, %rbx
    imulq %r12, %rbx         # rbx = i * m
    leaq (%rdx,%rbx,8), %rbx # rbx = &A[i*m]
    
    xorpd %xmm0, %xmm0
    xorq %r11, %r11          # r11 = 0 (pair index)
    
    # Process 2 elements at a time
    movq %r12, %r14
    shrq $1, %r14            # r14 = m / 2
    
.loop_q_vec:
    cmpq %r14, %r11
    jge .loop_q_remainder
    
    movupd (%rbx,%r11,16), %xmm1
    movupd (%r9,%r11,16), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    
    addq $1, %r11
    jmp .loop_q_vec
    
.loop_q_remainder:
    movq %r14, %r11
    shlq $1, %r11            # r11 = (m / 2) * 2
    
.loop_q_scalar:
    cmpq %r12, %r11
    jge .store_q
    
    movsd (%rbx,%r11,8), %xmm1
    movsd (%r9,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $1, %r11
    jmp .loop_q_scalar
    
.store_q:
    # Horizontal sum: xmm0[0] += xmm0[1]
    movapd %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, (%r8,%r10,8)
    addq $1, %r10
    jmp .loop_q
    
.done_q:
    # Compute s = A^T * r
    xorq %r10, %r10          # j = 0
    
.loop_s:
    cmpq %r12, %r10
    jge .done_s
    
    xorpd %xmm0, %xmm0
    xorq %r11, %r11          # i = 0
    
.loop_s_inner:
    cmpq %r13, %r11
    jge .store_s
    
    movq %r11, %rbx
    imulq %r12, %rbx
    addq %r10, %rbx
    movsd (%rdx,%rbx,8), %xmm1
    movsd (%rax,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $1, %r11
    jmp .loop_s_inner
    
.store_s:
    movsd %xmm0, (%rcx,%r10,8)
    addq $1, %r10
    jmp .loop_s
    
.done_s:
    popq %r13
    popq %r12
    popq %rbx
    ret
