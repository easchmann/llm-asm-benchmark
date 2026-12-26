.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments in registers:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
    # Stack arguments [relative to rbp]:
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
    
    # Load stack arguments into registers
    movq 16(%rbp), %r12   # r12 = A
    movq 24(%rbp), %r13   # r13 = B
    movq 32(%rbp), %r14   # r14 = F
    movq 40(%rbp), %r15   # r15 = C
    
    # ========== Part 1: E = A * B ==========
    # E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
    xorq %rbx, %rbx          # rbx = i
.loop1_i:
    cmpq %rdi, %rbx          # i < ni?
    jge .done1_i
    
    xorq %r10, %r10          # r10 = j
.loop1_j:
    cmpq %rsi, %r10          # j < nj?
    jge .done1_j
    
    xorpd %xmm0, %xmm0      # sum = 0.0
    xorq %r11, %r11          # r11 = k
.loop1_k:
    cmpq %rdx, %r11          # k < nk?
    jge .done1_k
    
    # Load A[i*nk + k]
    movq %rbx, %rax
    imulq %rdx, %rax
    addq %r11, %rax
    movsd (%r12,%rax,8), %xmm1
    
    # Load B[k*nj + j]
    movq %r11, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd (%r13,%rax,8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop1_k
.done1_k:
    
    # Store E[i*nj + j]
    movq %rbx, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    incq %r10
    jmp .loop1_j
.done1_j:
    
    incq %rbx
    jmp .loop1_i
.done1_i:
    
    # ========== Part 2: F = C * D ==========
    # F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j]
    movq 48(%rbp), %rax   # rax = D
    
    xorq %rbx, %rbx          # rbx = i
.loop2_i:
    cmpq %rsi, %rbx          # i < nj?
    jge .done2_i
    
    xorq %r10, %r10          # r10 = j
.loop2_j:
    cmpq %rcx, %r10          # j < nl?
    jge .done2_j
    
    xorpd %xmm0, %xmm0      # sum = 0.0
    xorq %r11, %r11          # r11 = k
.loop2_k:
    cmpq %r8, %r11           # k < nm?
    jge .done2_k
    
    # Load C[i*nm + k]
    movq %rbx, %rdx
    imulq %r8, %rdx
    addq %r11, %rdx
    movsd (%r15,%rdx,8), %xmm1
    
    # Load D[k*nl + j]
    movq %r11, %rdx
    imulq %rcx, %rdx
    addq %r10, %rdx
    movsd (%rax,%rdx,8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop2_k
.done2_k:
    
    # Store F[i*nl + j]
    movq %rbx, %rdx
    imulq %rcx, %rdx
    addq %r10, %rdx
    movsd %xmm0, (%r14,%rdx,8)
    
    incq %r10
    jmp .loop2_j
.done2_j:
    
    incq %rbx
    jmp .loop2_i
.done2_i:
    
    # ========== Part 3: G = E * F ==========
    # G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j]
    movq 56(%rbp), %rax   # rax = G
    
    xorq %rbx, %rbx          # rbx = i
.loop3_i:
    cmpq %rdi, %rbx          # i < ni?
    jge .done3_i
    
    xorq %r10, %r10          # r10 = j
.loop3_j:
    cmpq %rcx, %r10          # j < nl?
    jge .done3_j
    
    xorpd %xmm0, %xmm0      # sum = 0.0
    xorq %r11, %r11          # r11 = k
.loop3_k:
    cmpq %rsi, %r11          # k < nj?
    jge .done3_k
    
    # Load E[i*nj + k]
    movq %rbx, %rdx
    imulq %rsi, %rdx
    addq %r11, %rdx
    movsd (%r9,%rdx,8), %xmm1
    
    # Load F[k*nl + j]
    movq %r11, %rdx
    imulq %rcx, %rdx
    addq %r10, %rdx
    movsd (%r14,%rdx,8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop3_k
.done3_k:
    
    # Store G[i*nl + j]
    movq %rbx, %rdx
    imulq %rcx, %rdx
    addq %r10, %rdx
    movsd %xmm0, (%rax,%rdx,8)
    
    incq %r10
    jmp .loop3_j
.done3_j:
    
    incq %rbx
    jmp .loop3_i
.done3_i:
    
    # Return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
