.globl gemver
gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load stack arguments into saved registers
    movq 56(%rsp), %r12  # r12 = w
    movq 64(%rsp), %r13  # r13 = x
    movq 72(%rsp), %r14  # r14 = y
    movq 80(%rsp), %r15  # r15 = z
    
    # First loop: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq %r10, %r10
.L1_outer:
    cmpq %rdi, %r10
    jge .L1_done
    
    # Load u1[i] and u2[i]
    movq %r10, %rax
    shlq $3, %rax
    movsd (%rdx,%rax), %xmm2
    movsd (%r8,%rax), %xmm3
    
    xorq %r11, %r11
.L1_inner:
    cmpq %rdi, %r11
    jge .L1_next_i
    
    # Calculate A[i*n+j] offset
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    shlq $3, %rax
    
    movsd (%rsi,%rax), %xmm4
    
    # Load v1[j] and v2[j]
    movq %r11, %rbx
    shlq $3, %rbx
    movsd (%rcx,%rbx), %xmm5
    movsd (%r9,%rbx), %xmm6
    
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm4, (%rsi,%rax)
    
    incq %r11
    jmp .L1_inner
    
.L1_next_i:
    incq %r10
    jmp .L1_outer
    
.L1_done:
    # Second loop: x[i] += beta * sum(A[j*n+i] * y[j])
    xorq %r10, %r10
.L2_outer:
    cmpq %rdi, %r10
    jge .L2_done
    
    movq %r10, %rax
    shlq $3, %rax
    movsd (%r13,%rax), %xmm2
    
    xorpd %xmm4, %xmm4
    
    xorq %r11, %r11
.L2_inner:
    cmpq %rdi, %r11
    jge .L2_next_i
    
    # Calculate A[j*n+i] offset
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r10, %rax
    shlq $3, %rax
    
    movsd (%rsi,%rax), %xmm5
    
    movq %r11, %rbx
    shlq $3, %rbx
    movsd (%r14,%rbx), %xmm6
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r11
    jmp .L2_inner
    
.L2_next_i:
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm2
    
    movq %r10, %rax
    shlq $3, %rax
    movsd %xmm2, (%r13,%rax)
    
    incq %r10
    jmp .L2_outer
    
.L2_done:
    # Third loop: x[i] += z[i]
    xorq %r10, %r10
.L3_loop:
    cmpq %rdi, %r10
    jge .L3_done
    
    movq %r10, %rax
    shlq $3, %rax
    
    movsd (%r13,%rax), %xmm2
    movsd (%r15,%rax), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r13,%rax)
    
    incq %r10
    jmp .L3_loop
    
.L3_done:
    # Fourth loop: w[i] += alpha * sum(A[i*n+j] * x[j])
    xorq %r10, %r10
.L4_outer:
    cmpq %rdi, %r10
    jge .L4_done
    
    movq %r10, %rax
    shlq $3, %rax
    movsd (%r12,%rax), %xmm2
    
    xorpd %xmm4, %xmm4
    
    xorq %r11, %r11
.L4_inner:
    cmpq %rdi, %r11
    jge .L4_next_i
    
    # Calculate A[i*n+j] offset
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    shlq $3, %rax
    
    movsd (%rsi,%rax), %xmm5
    
    movq %r11, %rbx
    shlq $3, %rbx
    movsd (%r13,%rbx), %xmm6
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r11
    jmp .L4_inner
    
.L4_next_i:
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm2
    
    movq %r10, %rax
    shlq $3, %rax
    movsd %xmm2, (%r12,%rax)
    
    incq %r10
    jmp .L4_outer
    
.L4_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
