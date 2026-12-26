.globl mm3

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp+48] = A, [rsp+56] = B, [rsp+64] = F
    # [rsp+72] = C, [rsp+80] = D, [rsp+88] = G
    
    mov 48(%rsp), %r12  # A
    mov 56(%rsp), %r13  # B
    mov 64(%rsp), %r14  # F
    mov 72(%rsp), %r15  # C
    mov 80(%rsp), %rbx  # D
    
    # First: E = A * B
    xor %r10, %r10
L_ab_i:
    cmp %rdi, %r10
    jge L_ab_done
    
    xor %r11, %r11
L_ab_j:
    cmp %rsi, %r11
    jge L_ab_j_done
    
    xorpd %xmm0, %xmm0
    xor %rax, %rax
L_ab_k:
    cmp %rdx, %rax
    jge L_ab_k_done
    
    mov %r10, %rcx
    imul %rdx, %rcx
    add %rax, %rcx
    movsd (%r12,%rcx,8), %xmm1
    
    mov %rax, %rcx
    imul %rsi, %rcx
    add %r11, %rcx
    movsd (%r13,%rcx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp L_ab_k
L_ab_k_done:
    
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r11
    jmp L_ab_j
L_ab_j_done:
    
    inc %r10
    jmp L_ab_i
L_ab_done:
    
    # Second: F = C * D
    xor %r10, %r10
L_cd_i:
    cmp %rsi, %r10
    jge L_cd_done
    
    xor %r11, %r11
L_cd_j:
    cmp %rcx, %r11
    jge L_cd_j_done
    
    xorpd %xmm0, %xmm0
    xor %rax, %rax
L_cd_k:
    cmp %r8, %rax
    jge L_cd_k_done
    
    mov %r10, %rdx
    imul %r8, %rdx
    add %rax, %rdx
    movsd (%r15,%rdx,8), %xmm1
    
    mov %rax, %rdx
    imul %rcx, %rdx
    add %r11, %rdx
    movsd (%rbx,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp L_cd_k
L_cd_k_done:
    
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r11
    jmp L_cd_j
L_cd_j_done:
    
    inc %r10
    jmp L_cd_i
L_cd_done:
    
    # Third: G = E * F
    xor %r10, %r10
L_ef_i:
    cmp %rdi, %r10
    jge L_ef_done
    
    xor %r11, %r11
L_ef_j:
    cmp %rcx, %r11
    jge L_ef_j_done
    
    xorpd %xmm0, %xmm0
    xor %rax, %rax
L_ef_k:
    cmp %rsi, %rax
    jge L_ef_k_done
    
    mov %r10, %rdx
    imul %rsi, %rdx
    add %rax, %rdx
    movsd (%r9,%rdx,8), %xmm1
    
    mov %rax, %rdx
    imul %rcx, %rdx
    add %r11, %rdx
    movsd (%r14,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp L_ef_k
L_ef_k_done:
    
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov 88(%rsp), %rdx
    movsd %xmm0, (%rdx,%rax,8)
    
    inc %r11
    jmp L_ef_j
L_ef_j_done:
    
    inc %r10
    jmp L_ef_i
L_ef_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
