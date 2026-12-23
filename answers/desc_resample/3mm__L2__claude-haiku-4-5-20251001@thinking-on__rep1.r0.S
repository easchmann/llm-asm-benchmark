.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack offsets (relative to rbp):
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F
    # [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
    
    # Save dimensions to callee-saved registers for reuse
    mov %rdi, %rbx        # rbx = ni
    mov %rsi, %r12        # r12 = nj
    mov %rdx, %r13        # r13 = nk
    mov %rcx, %r14        # r14 = nl
    mov %r8, %r15         # r15 = nm
    
    # Step 1: Compute E = A*B (ni x nj)
    xor %rax, %rax
.L1_i:
    cmp %rbx, %rax
    jge .L1_i_end
    
    xor %rcx, %rcx
.L1_j:
    cmp %r12, %rcx
    jge .L1_j_end
    
    vxorpd %xmm0, %xmm0, %xmm0
    
    xor %rdx, %rdx
.L1_k:
    cmp %r13, %rdx
    jge .L1_k_end
    
    # Compute index for A[i*nk+k]
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    
    mov 16(%rbp), %r10
    vmovsd (%r10,%rsi), %xmm1
    
    # Compute index for B[k*nj+j]
    mov %rdx, %r11
    imul %r12, %r11
    add %rcx, %r11
    shl $3, %r11
    
    mov 24(%rbp), %r10
    vmovsd (%r10,%r11), %xmm2
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %rdx
    jmp .L1_k
    
.L1_k_end:
    mov %rax, %rsi
    imul %r12, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    vmovsd %xmm0, (%r9,%rsi)
    
    inc %rcx
    jmp .L1_j
    
.L1_j_end:
    inc %rax
    jmp .L1_i
    
.L1_i_end:
    
    # Step 2: Compute F = C*D (nj x nl)
    xor %rax, %rax
.L2_i:
    cmp %r12, %rax
    jge .L2_i_end
    
    xor %rcx, %rcx
.L2_j:
    cmp %r14, %rcx
    jge .L2_j_end
    
    vxorpd %xmm0, %xmm0, %xmm0
    
    xor %rdx, %rdx
.L2_k:
    cmp %r15, %rdx
    jge .L2_k_end
    
    # Compute index for C[i*nm+k]
    mov %rax, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    
    mov 40(%rbp), %r10
    vmovsd (%r10,%rsi), %xmm1
    
    # Compute index for D[k*nl+j]
    mov %rdx, %r11
    imul %r14, %r11
    add %rcx, %r11
    shl $3, %r11
    
    mov 48(%rbp), %r10
    vmovsd (%r10,%r11), %xmm2
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %rdx
    jmp .L2_k
    
.L2_k_end:
    mov 32(%rbp), %r10
    mov %rax, %rsi
    imul %r14, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    vmovsd %xmm0, (%r10,%rsi)
    
    inc %rcx
    jmp .L2_j
    
.L2_j_end:
    inc %rax
    jmp .L2_i
    
.L2_i_end:
    
    # Step 3: Compute G = E*F (ni x nl)
    xor %rax, %rax
.L3_i:
    cmp %rbx, %rax
    jge .L3_i_end
    
    xor %rcx, %rcx
.L3_j:
    cmp %r14, %rcx
    jge .L3_j_end
    
    vxorpd %xmm0, %xmm0, %xmm0
    
    xor %rdx, %rdx
.L3_k:
    cmp %r12, %rdx
    jge .L3_k_end
    
    # Compute index for E[i*nj+k]
    mov %rax, %rsi
    imul %r12, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    
    vmovsd (%r9,%rsi), %xmm1
    
    # Compute index for F[k*nl+j]
    mov %rdx, %r11
    imul %r14, %r11
    add %rcx, %r11
    shl $3, %r11
    
    mov 32(%rbp), %r10
    vmovsd (%r10,%r11), %xmm2
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %rdx
    jmp .L3_k
    
.L3_k_end:
    mov 56(%rbp), %r10
    mov %rax, %rsi
    imul %r14, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    vmovsd %xmm0, (%r10,%rsi)
    
    inc %rcx
    jmp .L3_j
    
.L3_j_end:
    inc %rax
    jmp .L3_i
    
.L3_i_end:
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    pop %rbp
    ret
