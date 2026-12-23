.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $64, %rsp
    
    # Save arguments to stack
    # [rbp-8] = ni, [rbp-16] = nj, [rbp-24] = nk
    # [rbp-32] = nl, [rbp-40] = nm, [rbp-48] = E
    # [rbp-56] = A, [rbp-64] = B
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)
    movq %r8, -40(%rbp)
    movq %r9, -48(%rbp)
    
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)
    
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)
    
    # Load F, C, D, G into registers
    movq 32(%rbp), %r12
    movq 40(%rbp), %r13
    movq 48(%rbp), %r14
    movq 56(%rbp), %r15
    
    # === E = A * B ===
    xorl %ecx, %ecx
.e_loop_i:
    cmpl -8(%rbp), %ecx
    jge .e_end_i
    
    xorl %edx, %edx
.e_loop_j:
    cmpl -16(%rbp), %edx
    jge .e_end_j
    
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d
.e_loop_k:
    cmpl -24(%rbp), %r8d
    jge .e_end_k
    
    movl %ecx, %eax
    imull -24(%rbp), %eax
    addl %r8d, %eax
    movq -56(%rbp), %r9
    movsd (%r9,%rax,8), %xmm1
    
    movl %r8d, %eax
    imull -16(%rbp), %eax
    addl %edx, %eax
    movq -64(%rbp), %r9
    movsd (%r9,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incl %r8d
    jmp .e_loop_k
    
.e_end_k:
    movl %ecx, %eax
    imull -16(%rbp), %eax
    addl %edx, %eax
    movq -48(%rbp), %r9
    movsd %xmm0, (%r9,%rax,8)
    
    incl %edx
    jmp .e_loop_j
    
.e_end_j:
    incl %ecx
    jmp .e_loop_i
    
.e_end_i:
    
    # === F = C * D ===
    xorl %ecx, %ecx
.f_loop_i:
    cmpl -16(%rbp), %ecx
    jge .f_end_i
    
    xorl %edx, %edx
.f_loop_j:
    cmpl -32(%rbp), %edx
    jge .f_end_j
    
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d
.f_loop_k:
    cmpl -40(%rbp), %r8d
    jge .f_end_k
    
    movl %ecx, %eax
    imull -40(%rbp), %eax
    addl %r8d, %eax
    movsd (%r13,%rax,8), %xmm1
    
    movl %r8d, %eax
    imull -32(%rbp), %eax
    addl %edx, %eax
    movsd (%r14,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incl %r8d
    jmp .f_loop_k
    
.f_end_k:
    movl %ecx, %eax
    imull -32(%rbp), %eax
    addl %edx, %eax
    movsd %xmm0, (%r12,%rax,8)
    
    incl %edx
    jmp .f_loop_j
    
.f_end_j:
    incl %ecx
    jmp .f_loop_i
    
.f_end_i:
    
    # === G = E * F ===
    xorl %ecx, %ecx
.g_loop_i:
    cmpl -8(%rbp), %ecx
    jge .g_end_i
    
    xorl %edx, %edx
.g_loop_j:
    cmpl -32(%rbp), %edx
    jge .g_end_j
    
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d
.g_loop_k:
    cmpl -16(%rbp), %r8d
    jge .g_end_k
    
    movl %ecx, %eax
    imull -16(%rbp), %eax
    addl %r8d, %eax
    movq -48(%rbp), %r9
    movsd (%r9,%rax,8), %xmm1
    
    movl %r8d, %eax
    imull -32(%rbp), %eax
    addl %edx, %eax
    movsd (%r12,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incl %r8d
    jmp .g_loop_k
    
.g_end_k:
    movl %ecx, %eax
    imull -32(%rbp), %eax
    addl %edx, %eax
    movq %r15, %r9
    movsd %xmm0, (%r9,%rax,8)
    
    incl %edx
    jmp .g_loop_j
    
.g_end_j:
    incl %ecx
    jmp .g_loop_i
    
.g_end_i:
    
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
