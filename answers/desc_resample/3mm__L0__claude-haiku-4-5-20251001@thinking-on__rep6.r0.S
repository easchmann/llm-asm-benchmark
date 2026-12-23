.globl mm3
mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp + 8] = A, [rsp + 16] = B, [rsp + 24] = F
    # [rsp + 32] = C, [rsp + 40] = D, [rsp + 48] = G
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    push %rbx
    push %r12
    
    # Save stack arguments to local variables
    mov 16(%rbp), %rax    # A
    mov %rax, -8(%rbp)
    mov 24(%rbp), %rax    # B
    mov %rax, -16(%rbp)
    mov 32(%rbp), %rax    # F
    mov %rax, -24(%rbp)
    mov 40(%rbp), %rax    # C
    mov %rax, -32(%rbp)
    mov 48(%rbp), %rax    # D
    mov %rax, -40(%rbp)
    mov 56(%rbp), %rax    # G
    mov %rax, -48(%rbp)
    
    # First: E = A × B
    xor %r10, %r10  # i = 0
.L1_i:
    cmp %rdi, %r10
    jge .L1_i_end
    
    xor %r11, %r11  # j = 0
.L1_j:
    cmp %rsi, %r11
    jge .L1_j_end
    
    xorpd %xmm2, %xmm2  # accumulator = 0.0
    xor %r12, %r12  # k = 0
.L1_k:
    cmp %rdx, %r12
    jge .L1_k_end
    
    # Load A[i*nk + k]
    mov %r10, %rax
    imul %rdx, %rax
    add %r12, %rax
    mov -8(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm0
    
    # Load B[k*nj + j]
    mov %r12, %rax
    imul %rsi, %rax
    add %r11, %rax
    mov -16(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm1
    
    # Accumulate
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    
    inc %r12
    jmp .L1_k
.L1_k_end:
    
    # Store E[i*nj + j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm2, (%r9, %rax, 8)
    
    inc %r11
    jmp .L1_j
.L1_j_end:
    inc %r10
    jmp .L1_i
.L1_i_end:
    
    # Second: F = C × D
    xor %r10, %r10  # i = 0
.L2_i:
    cmp %rsi, %r10
    jge .L2_i_end
    
    xor %r11, %r11  # j = 0
.L2_j:
    cmp %rcx, %r11
    jge .L2_j_end
    
    xorpd %xmm2, %xmm2
    xor %r12, %r12  # k = 0
.L2_k:
    cmp %r8, %r12
    jge .L2_k_end
    
    # Load C[i*nm + k]
    mov %r10, %rax
    imul %r8, %rax
    add %r12, %rax
    mov -32(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm0
    
    # Load D[k*nl + j]
    mov %r12, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov -40(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm1
    
    # Accumulate
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    
    inc %r12
    jmp .L2_k
.L2_k_end:
    
    # Store F[i*nl + j]
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov -24(%rbp), %rbx
    movsd %xmm2, (%rbx, %rax, 8)
    
    inc %r11
    jmp .L2_j
.L2_j_end:
    inc %r10
    jmp .L2_i
.L2_i_end:
    
    # Third: G = E × F
    xor %r10, %r10  # i = 0
.L3_i:
    cmp %rdi, %r10
    jge .L3_i_end
    
    xor %r11, %r11  # j = 0
.L3_j:
    cmp %rcx, %r11
    jge .L3_j_end
    
    xorpd %xmm2, %xmm2
    xor %r12, %r12  # k = 0
.L3_k:
    cmp %rsi, %r12
    jge .L3_k_end
    
    # Load E[i*nj + k]
    mov %r10, %rax
    imul %rsi, %rax
    add %r12, %rax
    movsd (%r9, %rax, 8), %xmm0
    
    # Load F[k*nl + j]
    mov %r12, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov -24(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm1
    
    # Accumulate
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    
    inc %r12
    jmp .L3_k
.L3_k_end:
    
    # Store G[i*nl + j]
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov -48(%rbp), %rbx
    movsd %xmm2, (%rbx, %rax, 8)
    
    inc %r11
    jmp .L3_j
.L3_j_end:
    inc %r10
    jmp .L3_i
.L3_i_end:
    
    # Cleanup and return
    pop %r12
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret
