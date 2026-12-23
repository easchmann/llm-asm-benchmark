.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save dimensions in callee-saved registers
    movq %rdi, %r12     # r12 = ni
    movq %rsi, %r13     # r13 = nj
    movq %rdx, %r14     # r14 = nk
    movq %rcx, %r15     # r15 = nl
    movq %r8, %rbx      # rbx = nm
    # r9 = E pointer
    
    # First: E = A * B (ni x nk * nk x nj = ni x nj)
    xorq %r11, %r11     # i = 0
.L1_i:
    cmpq %r12, %r11
    jge .L1_i_end
    
    xorl %eax, %eax     # j = 0
.L1_j:
    cmpl %r13d, %eax
    jge .L1_j_end
    
    pxor %xmm0, %xmm0   # sum = 0
    xorl %ecx, %ecx     # k = 0
.L1_k:
    cmpl %r14d, %ecx
    jge .L1_k_end
    
    # Compute index i*nk + k
    movq %r11, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    
    # Load A[i*nk + k]
    movq 16(%rbp), %rsi
    movsd (%rsi,%rdx,1), %xmm1
    
    # Compute index k*nj + j
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    
    # Load B[k*nj + j]
    movq 24(%rbp), %rsi
    movsd (%rsi,%rdx,1), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .L1_k
    
.L1_k_end:
    # Compute index i*nj + j
    movq %r11, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    
    # Store E[i*nj + j]
    movsd %xmm0, (%r9,%rdx,1)
    
    incq %rax
    jmp .L1_j
    
.L1_j_end:
    incq %r11
    jmp .L1_i
    
.L1_i_end:
    # Second: F = C * D (nj x nm * nm x nl = nj x nl)
    xorq %r11, %r11     # i = 0
.L2_i:
    cmpq %r13, %r11
    jge .L2_i_end
    
    xorl %eax, %eax     # j = 0
.L2_j:
    cmpl %r15d, %eax
    jge .L2_j_end
    
    pxor %xmm0, %xmm0   # sum = 0
    xorl %ecx, %ecx     # k = 0
.L2_k:
    cmpq %rbx, %rcx
    jge .L2_k_end
    
    # Compute index i*nm + k
    movq %r11, %rdx
    imulq %rbx, %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    
    # Load C[i*nm + k]
    movq 40(%rbp), %rsi
    movsd (%rsi,%rdx,1), %xmm1
    
    # Compute index k*nl + j
    movq %rcx, %rdx
    imulq %r15, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    
    # Load D[k*nl + j]
    movq 48(%rbp), %rsi
    movsd (%rsi,%rdx,1), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .L2_k
    
.L2_k_end:
    # Compute index i*nl + j
    movq %r11, %rdx
    imulq %r15, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    
    # Store F[i*nl + j]
    movq 32(%rbp), %rsi
    movsd %xmm0, (%rsi,%rdx,1)
    
    incq %rax
    jmp .L2_j
    
.L2_j_end:
    incq %r11
    jmp .L2_i
    
.L2_i_end:
    # Third: G = E * F (ni x nj * nj x nl = ni x nl)
    xorq %r11, %r11     # i = 0
.L3_i:
    cmpq %r12, %r11
    jge .L3_i_end
    
    xorl %eax, %eax     # j = 0
.L3_j:
    cmpl %r15d, %eax
    jge .L3_j_end
    
    pxor %xmm0, %xmm0   # sum = 0
    xorl %ecx, %ecx     # k = 0
.L3_k:
    cmpq %r13, %rcx
    jge .L3_k_end
    
    # Compute index i*nj + k
    movq %r11, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    
    # Load E[i*nj + k]
    movsd (%r9,%rdx,1), %xmm1
    
    # Compute index k*nl + j
    movq %rcx, %rdx
    imulq %r15, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    
    # Load F[k*nl + j]
    movq 32(%rbp), %rsi
    movsd (%rsi,%rdx,1), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .L3_k
    
.L3_k_end:
    # Compute index i*nl + j
    movq %r11, %rdx
    imulq %r15, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    
    # Store G[i*nl + j]
    movq 56(%rbp), %rsi
    movsd %xmm0, (%rsi,%rdx,1)
    
    incq %rax
    jmp .L3_j
    
.L3_j_end:
    incq %r11
    jmp .L3_i
    
.L3_i_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
