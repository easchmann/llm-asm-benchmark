.globl bicg
bicg:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    
    movq 32(%rsp), %r12  # r pointer (7th argument on stack)
    
    # Initialize s[0..m-1] = 0.0
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r10, %r10
    
.init_s_loop:
    cmpq %rdi, %r10
    jge .init_s_done
    
    # Try to process 4 elements at a time
    leaq 4(%r10), %rax
    cmpq %rdi, %rax
    jle .init_s_vec
    
    # Scalar path for remaining elements
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %r10, 8)
    incq %r10
    jmp .init_s_loop
    
.init_s_vec:
    vmovupd %ymm0, (%rcx, %r10, 8)
    addq $4, %r10
    jmp .init_s_loop
    
.init_s_done:
    # Main computation loop
    xorq %r10, %r10  # i = 0
    
.outer_loop:
    cmpq %rsi, %r10
    jge .exit
    
    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8, %r10, 8)
    
    # Load r[i]
    movsd (%r12, %r10, 8), %xmm1
    
    xorq %r11, %r11  # j = 0
    
.inner_loop:
    cmpq %rdi, %r11
    jge .inner_done
    
    # Compute A[i*m + j] address
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load A[i*m + j]
    movsd (%rdx, %rax, 8), %xmm2
    
    # s[j] += r[i] * A[i*m + j]
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, (%rcx, %r11, 8)
    
    # q[i] += A[i*m + j] * p[j]
    movsd %xmm2, %xmm4
    movsd (%r9, %r11, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, (%r8, %r10, 8)
    
    incq %r11
    jmp .inner_loop
    
.inner_done:
    incq %r10
    jmp .outer_loop
    
.exit:
    popq %r12
    popq %rbx
    popq %rbp
    retq
