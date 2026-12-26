.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $0x40, %rsp
    
    # Save dimensions to stack
    movq %rdi, (%rsp)       # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    
    # Load pointers from stack arguments
    movq 16(%rbp), %r10     # *A
    movq 24(%rbp), %r11     # *B
    movq 32(%rbp), %r12     # *F
    movq 40(%rbp), %r13     # *C
    movq 48(%rbp), %r14     # *D
    movq 56(%rbp), %r15     # *G
    
    # Compute E = A * B (ni x nj = (ni x nk) * (nk x nj))
    xorq %rbx, %rbx         # i = 0
.loop_e_i:
    cmpq (%rsp), %rbx
    jge .end_e_i
    
    xorq %rcx, %rcx         # j = 0
.loop_e_j:
    cmpq 8(%rsp), %rcx
    jge .end_e_j
    
    pxor %xmm0, %xmm0       # sum = 0
    xorq %rax, %rax         # k = 0
.loop_e_k:
    cmpq 16(%rsp), %rax
    jge .end_e_k
    
    # Load A[i*nk+k]
    movq %rbx, %rdx
    imulq 16(%rsp), %rdx
    addq %rax, %rdx
    movsd (%r10, %rdx, 8), %xmm1
    
    # Load B[k*nj+j]
    movq %rax, %rdx
    imulq 8(%rsp), %rdx
    addq %rcx, %rdx
    movsd (%r11, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    jmp .loop_e_k
.end_e_k:
    
    # Store E[i*nj+j]
    movq %rbx, %rdx
    imulq 8(%rsp), %rdx
    addq %rcx, %rdx
    movsd %xmm0, (%r9, %rdx, 8)
    
    incq %rcx
    jmp .loop_e_j
.end_e_j:
    
    incq %rbx
    jmp .loop_e_i
.end_e_i:
    
    # Compute F = C * D (nj x nl = (nj x nm) * (nm x nl))
    xorq %rbx, %rbx         # i = 0
.loop_f_i:
    cmpq 8(%rsp), %rbx
    jge .end_f_i
    
    xorq %rcx, %rcx         # j = 0
.loop_f_j:
    cmpq 24(%rsp), %rcx
    jge .end_f_j
    
    pxor %xmm0, %xmm0       # sum = 0
    xorq %rax, %rax         # k = 0
.loop_f_k:
    cmpq 32(%rsp), %rax
    jge .end_f_k
    
    # Load C[i*nm+k]
    movq %rbx, %rdx
    imulq 32(%rsp), %rdx
    addq %rax, %rdx
    movsd (%r13, %rdx, 8), %xmm1
    
    # Load D[k*nl+j]
    movq %rax, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    movsd (%r14, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    jmp .loop_f_k
.end_f_k:
    
    # Store F[i*nl+j]
    movq %rbx, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    movsd %xmm0, (%r12, %rdx, 8)
    
    incq %rcx
    jmp .loop_f_j
.end_f_j:
    
    incq %rbx
    jmp .loop_f_i
.end_f_i:
    
    # Compute G = E * F (ni x nl = (ni x nj) * (nj x nl))
    xorq %rbx, %rbx         # i = 0
.loop_g_i:
    cmpq (%rsp), %rbx
    jge .end_g_i
    
    xorq %rcx, %rcx         # j = 0
.loop_g_j:
    cmpq 24(%rsp), %rcx
    jge .end_g_j
    
    pxor %xmm0, %xmm0       # sum = 0
    xorq %rax, %rax         # k = 0
.loop_g_k:
    cmpq 8(%rsp), %rax
    jge .end_g_k
    
    # Load E[i*nj+k]
    movq %rbx, %rdx
    imulq 8(%rsp), %rdx
    addq %rax, %rdx
    movsd (%r9, %rdx, 8), %xmm1
    
    # Load F[k*nl+j]
    movq %rax, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    movsd (%r12, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    jmp .loop_g_k
.end_g_k:
    
    # Store G[i*nl+j]
    movq %rbx, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    movsd %xmm0, (%r15, %rdx, 8)
    
    incq %rcx
    jmp .loop_g_j
.end_g_j:
    
    incq %rbx
    jmp .loop_g_i
.end_g_i:
    
    addq $0x40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
