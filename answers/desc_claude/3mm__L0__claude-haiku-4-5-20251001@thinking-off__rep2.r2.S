.globl mm3
.type mm3, @function

mm3:
    # Arguments (System V calling convention):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp+8] = A, [rsp+16] = B, [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
    
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # ni
    mov %rsi, %r13        # nj
    mov %rdx, %r14        # nk
    mov %rcx, %r15        # nl
    mov %r8, %rbx         # nm
    mov %r9, %r10         # E
    
    # Load remaining arguments from stack (accessed via rbp)
    # After push %rbp, arguments are at rbp+16, rbp+24, etc.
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
    
    # Phase 1: E = A * B
    xor %r8, %r8          # i = 0
.L1_i:
    cmp %r12, %r8
    jge .L1_done
    
    xor %r9, %r9          # j = 0
.L1_j:
    cmp %r13, %r9
    jge .L1_j_end
    
    # E[i*nj + j] = 0
    xorpd %xmm1, %xmm1
    
    xor %r11, %r11        # k = 0
.L1_k:
    cmp %r14, %r11
    jge .L1_k_end
    
    # A[i*nk + k]
    mov %r8, %rax
    imul %r14, %rax
    add %r11, %rax
    mov -8(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm0
    
    # B[k*nj + j]
    mov %r11, %rax
    imul %r13, %rax
    add %r9, %rax
    mov -16(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r11
    jmp .L1_k
.L1_k_end:
    
    # Store E[i*nj + j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm1, (%r10, %rax, 8)
    
    inc %r9
    jmp .L1_j
.L1_j_end:
    
    inc %r8
    jmp .L1_i
.L1_done:
    
    # Phase 2: F = C * D
    xor %r8, %r8          # i = 0
.L2_i:
    cmp %r13, %r8
    jge .L2_done
    
    xor %r9, %r9          # j = 0
.L2_j:
    cmp %r15, %r9
    jge .L2_j_end
    
    # F[i*nl + j] = 0
    xorpd %xmm1, %xmm1
    
    xor %r11, %r11        # k = 0
.L2_k:
    cmp %rbx, %r11
    jge .L2_k_end
    
    # C[i*nm + k]
    mov %r8, %rax
    imul %rbx, %rax
    add %r11, %rax
    mov -32(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm0
    
    # D[k*nl + j]
    mov %r11, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -40(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r11
    jmp .L2_k
.L2_k_end:
    
    # Store F[i*nl + j]
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -24(%rbp), %rcx
    movsd %xmm1, (%rcx, %rax, 8)
    
    inc %r9
    jmp .L2_j
.L2_j_end:
    
    inc %r8
    jmp .L2_i
.L2_done:
    
    # Phase 3: G = E * F
    xor %r8, %r8          # i = 0
.L3_i:
    cmp %r12, %r8
    jge .L3_done
    
    xor %r9, %r9          # j = 0
.L3_j:
    cmp %r15, %r9
    jge .L3_j_end
    
    # G[i*nl + j] = 0
    xorpd %xmm1, %xmm1
    
    xor %r11, %r11        # k = 0
.L3_k:
    cmp %r13, %r11
    jge .L3_k_end
    
    # E[i*nj + k]
    mov %r8, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r10, %rax, 8), %xmm0
    
    # F[k*nl + j]
    mov %r11, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -24(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    inc %r11
    jmp .L3_k
.L3_k_end:
    
    # Store G[i*nl + j]
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -48(%rbp), %rcx
    movsd %xmm1, (%rcx, %rax, 8)
    
    inc %r9
    jmp .L3_j
.L3_j_end:
    
    inc %r8
    jmp .L3_i
.L3_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
