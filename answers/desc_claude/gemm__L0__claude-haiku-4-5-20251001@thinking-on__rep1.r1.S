.globl gemm
gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Move parameters to convenient registers
    mov %r8, %r10       # r10 = A
    mov %rcx, %r11      # r11 = C
    
    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm6
    vbroadcastsd %xmm1, %ymm7
    
    xor %r8, %r8        # i = 0
    
.L_i_loop:
    cmp %r8, %rdi
    jge .L_i_end
    
    # Calculate base offset: i * nj
    mov %r8, %r12
    imul %rsi, %r12
    
    # Phase 1: Multiply C row by beta
    xor %rcx, %rcx      # j = 0
    
    # Vectorized loop: process 4 elements at a time
    mov %rsi, %r13
    shr $2, %r13
    shl $2, %r13        # r13 = (nj / 4) * 4
    
.L_beta_vec:
    cmp %rcx, %r13
    jle .L_beta_scalar
    
    mov %r12, %r15
    add %rcx, %r15
    vmovupd (%r11, %r15, 8), %ymm2
    vmulpd %ymm7, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %r15, 8)
    
    add $4, %rcx
    jmp .L_beta_vec
    
.L_beta_scalar:
    cmp %rcx, %rsi
    jge .L_beta_end
    
    mov %r12, %r13
    add %rcx, %r13
    movsd (%r11, %r13, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r11, %r13, 8)
    
    inc %rcx
    jmp .L_beta_scalar
    
.L_beta_end:
    
    # Phase 2: K loop
    xor %r14, %r14      # k = 0
    
.L_k_loop:
    cmp %r14, %rdx
    jge .L_k_end
    
    # Load A[i*nk + k]
    mov %r8, %r13
    imul %rdx, %r13
    add %r14, %r13
    movsd (%r10, %r13, 8), %xmm2
    
    xor %rcx, %rcx      # j = 0
    
    # Vectorized j loop
    mov %rsi, %r13
    shr $2, %r13
    shl $2, %r13
    
.L_j_vec:
    cmp %rcx, %r13
    jle .L_j_scalar
    
    # Load B[k*nj + j]
    mov %r14, %r15
    imul %rsi, %r15
    add %rcx, %r15
    vmovupd (%r9, %r15, 8), %ymm3
    
    # Broadcast A[i*nk + k]
    vbroadcastsd %xmm2, %ymm4
    
    # Load C[i*nj + j]
    mov %r12, %r15
    add %rcx, %r15
    vmovupd (%r11, %r15, 8), %ymm5
    
    # C += alpha * A * B
    vmulpd %ymm4, %ymm3, %ymm3
    vmulpd %ymm6, %ymm3, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r11, %r15, 8)
    
    add $4, %rcx
    jmp .L_j_vec
    
.L_j_scalar:
    cmp %rcx, %rsi
    jge .L_j_end
    
    # Load B[k*nj + j]
    mov %r14, %r13
    imul %rsi, %r13
    add %rcx, %r13
    movsd (%r9, %r13, 8), %xmm3
    
    # Load C[i*nj + j]
    mov %r12, %r15
    add %rcx, %r15
    movsd (%r11, %r15, 8), %xmm4
    
    # C += alpha * A * B
    mulsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r11, %r15, 8)
    
    inc %rcx
    jmp .L_j_scalar
    
.L_j_end:
    
    inc %r14
    jmp .L_k_loop
    
.L_k_end:
    
    inc %r8
    jmp .L_i_loop
    
.L_i_end:
    
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
