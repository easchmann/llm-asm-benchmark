.globl gemver
gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq 16(%rbp), %r10  # w
    movq 24(%rbp), %r11  # x
    movq 32(%rbp), %r12  # y
    movq 40(%rbp), %r13  # z
    
    # Step 1: A += u1*v1^T + u2*v2^T
    xorq %rax, %rax
.L1_i:
    cmpq %rdi, %rax
    jge .L1_end
    
    movq %rax, %r14
    imulq %rdi, %r14
    
    movsd (%rdx,%rax,8), %xmm2  # u1[i]
    movsd (%r8,%rax,8), %xmm3   # u2[i]
    
    xorq %rbx, %rbx
.L1_j:
    cmpq %rdi, %rbx
    jge .L1_i_inc
    
    movsd (%rcx,%rbx,8), %xmm4  # v1[j]
    movsd (%r9,%rbx,8), %xmm5   # v2[j]
    
    movq %r14, %r15
    addq %rbx, %r15
    
    movsd (%rsi,%r15,8), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, (%rsi,%r15,8)
    
    addq $1, %rbx
    jmp .L1_j
.L1_i_inc:
    addq $1, %rax
    jmp .L1_i
.L1_end:
    
    # Step 2: x += beta*A^T*y + z
    xorq %rax, %rax
.L2_i:
    cmpq %rdi, %rax
    jge .L2_end
    
    pxor %xmm2, %xmm2
    xorq %rbx, %rbx
.L2_j:
    cmpq %rdi, %rbx
    jge .L2_i_inc
    
    movq %rbx, %r14
    imulq %rdi, %r14
    addq %rax, %r14
    
    movsd (%rsi,%r14,8), %xmm3
    movsd (%r12,%rbx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    addq $1, %rbx
    jmp .L2_j
.L2_i_inc:
    mulsd %xmm1, %xmm2
    addsd (%r13,%rax,8), %xmm2
    addsd (%r11,%rax,8), %xmm2
    movsd %xmm2, (%r11,%rax,8)
    
    addq $1, %rax
    jmp .L2_i
.L2_end:
    
    # Step 3: w += alpha*A*x
    xorq %rax, %rax
.L3_i:
    cmpq %rdi, %rax
    jge .L3_end
    
    movq %rax, %r14
    imulq %rdi, %r14
    
    pxor %xmm2, %xmm2
    xorq %rbx, %rbx
.L3_j:
    cmpq %rdi, %rbx
    jge .L3_i_inc
    
    movq %r14, %r15
    addq %rbx, %r15
    
    movsd (%rsi,%r15,8), %xmm3
    movsd (%r11,%rbx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    addq $1, %rbx
    jmp .L3_j
.L3_i_inc:
    mulsd %xmm0, %xmm2
    addsd (%r10,%rax,8), %xmm2
    movsd %xmm2, (%r10,%rax,8)
    
    addq $1, %rax
    jmp .L3_i
.L3_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
