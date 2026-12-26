.text
.globl mm3

mm3:
    push %rbx
    push %r12
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp + 24] = A, [rsp + 32] = B, [rsp + 40] = F, [rsp + 48] = C, [rsp + 56] = D, [rsp + 64] = G
    
    # Stage 1: E = A * B
    # for i = 0..ni: for j = 0..nj: E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    
    xor %rax, %rax
L1_i:
    cmp %rdi, %rax
    jge L1_i_done
    
    xor %rbx, %rbx
L1_j:
    cmp %rsi, %rbx
    jge L1_j_done
    
    xorpd %xmm0, %xmm0
    xor %r10, %r10
L1_k:
    cmp %rdx, %r10
    jge L1_k_done
    
    mov 24(%rsp), %r11
    mov %rax, %r12
    imul %rdx, %r12
    add %r10, %r12
    shl $3, %r12
    movsd (%r11, %r12), %xmm1
    
    mov 32(%rsp), %r11
    mov %r10, %r12
    imul %rsi, %r12
    add %rbx, %r12
    shl $3, %r12
    movsd (%r11, %r12), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp L1_k
    
L1_k_done:
    mov %rax, %r11
    imul %rsi, %r11
    add %rbx, %r11
    shl $3, %r11
    movsd %xmm0, (%r9, %r11)
    
    inc %rbx
    jmp L1_j
    
L1_j_done:
    inc %rax
    jmp L1_i
    
L1_i_done:
    # Stage 2: F = C * D
    # for i = 0..nj: for j = 0..nl: F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    
    xor %rax, %rax
L2_i:
    cmp %rsi, %rax
    jge L2_i_done
    
    xor %rbx, %rbx
L2_j:
    cmp %rcx, %rbx
    jge L2_j_done
    
    xorpd %xmm0, %xmm0
    xor %r10, %r10
L2_k:
    cmp %r8, %r10
    jge L2_k_done
    
    mov 48(%rsp), %r11
    mov %rax, %r12
    imul %r8, %r12
    add %r10, %r12
    shl $3, %r12
    movsd (%r11, %r12), %xmm1
    
    mov 56(%rsp), %r11
    mov %r10, %r12
    imul %rcx, %r12
    add %rbx, %r12
    shl $3, %r12
    movsd (%r11, %r12), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp L2_k
    
L2_k_done:
    mov 40(%rsp), %r11
    mov %rax, %r12
    imul %rcx, %r12
    add %rbx, %r12
    shl $3, %r12
    movsd %xmm0, (%r11, %r12)
    
    inc %rbx
    jmp L2_j
    
L2_j_done:
    inc %rax
    jmp L2_i
    
L2_i_done:
    # Stage 3: G = E * F
    # for i = 0..ni: for j = 0..nl: G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    
    xor %rax, %rax
L3_i:
    cmp %rdi, %rax
    jge L3_i_done
    
    xor %rbx, %rbx
L3_j:
    cmp %rcx, %rbx
    jge L3_j_done
    
    xorpd %xmm0, %xmm0
    xor %r10, %r10
L3_k:
    cmp %rsi, %r10
    jge L3_k_done
    
    mov %rax, %r11
    imul %rsi, %r11
    add %r10, %r11
    shl $3, %r11
    movsd (%r9, %r11), %xmm1
    
    mov 40(%rsp), %r12
    mov %r10, %r11
    imul %rcx, %r11
    add %rbx, %r11
    shl $3, %r11
    movsd (%r12, %r11), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp L3_k
    
L3_k_done:
    mov 64(%rsp), %r11
    mov %rax, %r12
    imul %rcx, %r12
    add %rbx, %r12
    shl $3, %r12
    movsd %xmm0, (%r11, %r12)
    
    inc %rbx
    jmp L3_j
    
L3_j_done:
    inc %rax
    jmp L3_i
    
L3_i_done:
    pop %r12
    pop %rbx
    ret
