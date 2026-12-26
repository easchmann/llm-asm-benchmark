.globl mm3
.text
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8 = nm
    # %r9 = E (pointer)
    # 16(%rbp) = A (pointer)
    # 24(%rbp) = B (pointer)
    # 32(%rbp) = F (pointer)
    # 40(%rbp) = C (pointer)
    # 48(%rbp) = D (pointer)
    # 56(%rbp) = G (pointer)
    
    # Stage 1: E = A * B (A: ni x nk, B: nk x nj, E: ni x nj)
    xorq %r12, %r12
.s1_i_loop:
    cmpq %rdi, %r12
    jge .s1_done
    xorq %r13, %r13
.s1_j_loop:
    cmpq %rsi, %r13
    jge .s1_i_inc
    pxor %xmm0, %xmm0
    xorq %r14, %r14
.s1_k_loop:
    cmpq %rdx, %r14
    jge .s1_store
    movq %r12, %rax
    imulq %rdx, %rax
    addq %r14, %rax
    movq 16(%rbp), %r10
    movsd (%r10, %rax, 8), %xmm1
    movq %r14, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movq 24(%rbp), %r10
    movsd (%r10, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r14
    jmp .s1_k_loop
.s1_store:
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movsd %xmm0, (%r9, %rax, 8)
    incq %r13
    jmp .s1_j_loop
.s1_i_inc:
    incq %r12
    jmp .s1_i_loop
    
.s1_done:
    # Stage 2: F = C * D (C: nj x nm, D: nm x nl, F: nj x nl)
    xorq %r12, %r12
.s2_i_loop:
    cmpq %rsi, %r12
    jge .s2_done
    xorq %r13, %r13
.s2_j_loop:
    cmpq %rcx, %r13
    jge .s2_i_inc
    pxor %xmm0, %xmm0
    xorq %r14, %r14
.s2_k_loop:
    cmpq %r8, %r14
    jge .s2_store
    movq %r12, %rax
    imulq %r8, %rax
    addq %r14, %rax
    movq 40(%rbp), %r10
    movsd (%r10, %rax, 8), %xmm1
    movq %r14, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movq 48(%rbp), %r10
    movsd (%r10, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r14
    jmp .s2_k_loop
.s2_store:
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movq 32(%rbp), %r10
    movsd %xmm0, (%r10, %rax, 8)
    incq %r13
    jmp .s2_j_loop
.s2_i_inc:
    incq %r12
    jmp .s2_i_loop
    
.s2_done:
    # Stage 3: G = E * F (E: ni x nj, F: nj x nl, G: ni x nl)
    xorq %r12, %r12
.s3_i_loop:
    cmpq %rdi, %r12
    jge .s3_done
    xorq %r13, %r13
.s3_j_loop:
    cmpq %rcx, %r13
    jge .s3_i_inc
    pxor %xmm0, %xmm0
    xorq %r14, %r14
.s3_k_loop:
    cmpq %rsi, %r14
    jge .s3_store
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    movsd (%r9, %rax, 8), %xmm1
    movq %r14, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movq 32(%rbp), %r10
    movsd (%r10, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r14
    jmp .s3_k_loop
.s3_store:
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    movq 56(%rbp), %r10
    movsd %xmm0, (%r10, %rax, 8)
    incq %r13
    jmp .s3_j_loop
.s3_i_inc:
    incq %r12
    jmp .s3_i_loop
    
.s3_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
