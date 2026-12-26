.globl mm3
.align 16
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
    
    movq %r9, %r12              # r12 = E
    movq 16(%rbp), %r13         # r13 = A
    movq 24(%rbp), %r14         # r14 = B
    movq 32(%rbp), %r15         # r15 = F
    movq 40(%rbp), %rbx         # rbx = C
    movq 48(%rbp), %r10         # r10 = D
    movq 56(%rbp), %r11         # r11 = G
    
    # Save parameters on stack
    subq $48, %rsp
    movq %rdi, 0(%rsp)          # 0(%rsp) = ni
    movq %rsi, 8(%rsp)          # 8(%rsp) = nj
    movq %rdx, 16(%rsp)         # 16(%rsp) = nk
    movq %rcx, 24(%rsp)         # 24(%rsp) = nl
    movq %r8, 32(%rsp)          # 32(%rsp) = nm
    
    # Phase 1: E = A * B
    xorq %r8, %r8               # i = 0
.phase1_i_loop:
    cmpq 0(%rsp), %r8           # i < ni?
    jge .phase1_done
    xorq %r9, %r9               # j = 0
.phase1_j_loop:
    cmpq 8(%rsp), %r9           # j < nj?
    jge .phase1_j_done
    
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorq %rax, %rax             # k = 0
.phase1_k_loop:
    cmpq 16(%rsp), %rax         # k < nk?
    jge .phase1_k_done
    
    # E[i*nj + j] += A[i*nk + k] * B[k*nj + j]
    movq %r8, %rcx
    imulq 16(%rsp), %rcx        # rcx = i*nk
    addq %rax, %rcx             # rcx = i*nk + k
    vmovsd (%r13,%rcx,8), %xmm1 # xmm1 = A[i*nk + k]
    
    movq %rax, %rcx
    imulq 8(%rsp), %rcx         # rcx = k*nj
    addq %r9, %rcx              # rcx = k*nj + j
    vmovsd (%r14,%rcx,8), %xmm2 # xmm2 = B[k*nj + j]
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rax
    jmp .phase1_k_loop
.phase1_k_done:
    
    movq %r8, %rcx
    imulq 8(%rsp), %rcx         # rcx = i*nj
    addq %r9, %rcx              # rcx = i*nj + j
    vmovsd %xmm0, (%r12,%rcx,8) # E[i*nj + j] = sum
    
    incq %r9
    jmp .phase1_j_loop
.phase1_j_done:
    incq %r8
    jmp .phase1_i_loop
.phase1_done:
    
    # Phase 2: F = C * D
    xorq %r8, %r8               # i = 0
.phase2_i_loop:
    cmpq 8(%rsp), %r8           # i < nj?
    jge .phase2_done
    xorq %r9, %r9               # j = 0
.phase2_j_loop:
    cmpq 24(%rsp), %r9          # j < nl?
    jge .phase2_j_done
    
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorq %rax, %rax             # k = 0
.phase2_k_loop:
    cmpq 32(%rsp), %rax         # k < nm?
    jge .phase2_k_done
    
    # F[i*nl + j] += C[i*nm + k] * D[k*nl + j]
    movq %r8, %rcx
    imulq 32(%rsp), %rcx        # rcx = i*nm
    addq %rax, %rcx             # rcx = i*nm + k
    vmovsd (%rbx,%rcx,8), %xmm1 # xmm1 = C[i*nm + k]
    
    movq %rax, %rcx
    imulq 24(%rsp), %rcx        # rcx = k*nl
    addq %r9, %rcx              # rcx = k*nl + j
    vmovsd (%r10,%rcx,8), %xmm2 # xmm2 = D[k*nl + j]
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rax
    jmp .phase2_k_loop
.phase2_k_done:
    
    movq %r8, %rcx
    imulq 24(%rsp), %rcx        # rcx = i*nl
    addq %r9, %rcx              # rcx = i*nl + j
    vmovsd %xmm0, (%r15,%rcx,8) # F[i*nl + j] = sum
    
    incq %r9
    jmp .phase2_j_loop
.phase2_j_done:
    incq %r8
    jmp .phase2_i_loop
.phase2_done:
    
    # Phase 3: G = E * F
    xorq %r8, %r8               # i = 0
.phase3_i_loop:
    cmpq 0(%rsp), %r8           # i < ni?
    jge .phase3_done
    xorq %r9, %r9               # j = 0
.phase3_j_loop:
    cmpq 24(%rsp), %r9          # j < nl?
    jge .phase3_j_done
    
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorq %rax, %rax             # k = 0
.phase3_k_loop:
    cmpq 8(%rsp), %rax          # k < nj?
    jge .phase3_k_done
    
    # G[i*nl + j] += E[i*nj + k] * F[k*nl + j]
    movq %r8, %rcx
    imulq 8(%rsp), %rcx         # rcx = i*nj
    addq %rax, %rcx             # rcx = i*nj + k
    vmovsd (%r12,%rcx,8), %xmm1 # xmm1 = E[i*nj + k]
    
    movq %rax, %rcx
    imulq 24(%rsp), %rcx        # rcx = k*nl
    addq %r9, %rcx              # rcx = k*nl + j
    vmovsd (%r15,%rcx,8), %xmm2 # xmm2 = F[k*nl + j]
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rax
    jmp .phase3_k_loop
.phase3_k_done:
    
    movq %r8, %rcx
    imulq 24(%rsp), %rcx        # rcx = i*nl
    addq %r9, %rcx              # rcx = i*nl + j
    vmovsd %xmm0, (%r11,%rcx,8) # G[i*nl + j] = sum
    
    incq %r9
    jmp .phase3_j_loop
.phase3_j_done:
    incq %r8
    jmp .phase3_i_loop
.phase3_done:
    
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
