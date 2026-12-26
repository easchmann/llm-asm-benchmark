.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
    
    # First matrix multiplication: E = A * B
    movq 16(%rbp), %r12   # A
    movq 24(%rbp), %r13   # B
    
    xorq %r10, %r10       # i = 0
.L1_i:
    cmpq %rdi, %r10       # i < ni?
    jge .L1_done
    
    xorq %r11, %r11       # j = 0
.L1_j:
    cmpq %rsi, %r11       # j < nj?
    jge .L1_j_done
    
    xorpd %xmm0, %xmm0    # E[i*nj+j] accumulator = 0
    
    xorq %rbx, %rbx       # k = 0
.L1_k:
    cmpq %rdx, %rbx       # k < nk?
    jge .L1_k_done
    
    # Load A[i * nk + k]
    movq %r10, %rax
    imulq %rdx, %rax
    addq %rbx, %rax
    movsd (%r12, %rax, 8), %xmm1
    
    # Load B[k * nj + j]
    movq %rbx, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbx
    jmp .L1_k
    
.L1_k_done:
    # Store E[i * nj + j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd %xmm0, (%r9, %rax, 8)
    
    incq %r11
    jmp .L1_j
    
.L1_j_done:
    incq %r10
    jmp .L1_i
    
.L1_done:
    # Second matrix multiplication: F = C * D
    movq 40(%rbp), %r12   # C
    movq 48(%rbp), %r13   # D
    movq 32(%rbp), %r14   # F
    
    xorq %r10, %r10       # i = 0
.L2_i:
    cmpq %rsi, %r10       # i < nj?
    jge .L2_done
    
    xorq %r11, %r11       # j = 0
.L2_j:
    cmpq %rcx, %r11       # j < nl?
    jge .L2_j_done
    
    xorpd %xmm0, %xmm0    # F[i*nl+j] accumulator = 0
    
    xorq %rbx, %rbx       # k = 0
.L2_k:
    cmpq %r8, %rbx        # k < nm?
    jge .L2_k_done
    
    # Load C[i * nm + k]
    movq %r10, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    movsd (%r12, %rax, 8), %xmm1
    
    # Load D[k * nl + j]
    movq %rbx, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbx
    jmp .L2_k
    
.L2_k_done:
    # Store F[i * nl + j]
    movq %r10, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
    incq %r11
    jmp .L2_j
    
.L2_j_done:
    incq %r10
    jmp .L2_i
    
.L2_done:
    # Third matrix multiplication: G = E * F
    movq 56(%rbp), %r12   # G
    
    xorq %r10, %r10       # i = 0
.L3_i:
    cmpq %rdi, %r10       # i < ni?
    jge .L3_done
    
    xorq %r11, %r11       # j = 0
.L3_j:
    cmpq %rcx, %r11       # j < nl?
    jge .L3_j_done
    
    xorpd %xmm0, %xmm0    # G[i*nl+j] accumulator = 0
    
    xorq %rbx, %rbx       # k = 0
.L3_k:
    cmpq %rsi, %rbx       # k < nj?
    jge .L3_k_done
    
    # Load E[i * nj + k]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %rbx, %rax
    movsd (%r9, %rax, 8), %xmm1
    
    # Load F[k * nl + j]
    movq %rbx, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbx
    jmp .L3_k
    
.L3_k_done:
    # Store G[i * nl + j]
    movq %r10, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd %xmm0, (%r12, %rax, 8)
    
    incq %r11
    jmp .L3_j
    
.L3_j_done:
    incq %r10
    jmp .L3_i
    
.L3_done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
