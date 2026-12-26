.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F, [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
    
    mov %rdi, %r12       # r12 = ni
    mov %rsi, %r13       # r13 = nj
    mov %rdx, %r14       # r14 = nk
    mov %rcx, %r15       # r15 = nl
    mov %r8, -8(%rbp)    # [rbp-8] = nm
    
    mov 16(%rbp), %rbx   # rbx = A
    mov 24(%rbp), %r8    # r8 = B
    mov 32(%rbp), %r10   # r10 = F
    mov 40(%rbp), %r11   # r11 = C
    
    # Phase 1: E = A * B (ni x nj = ni x nk * nk x nj)
    xor %rax, %rax       # i = 0
.p1_i:
    cmp %r12, %rax
    jge .p1_done
    xor %rcx, %rcx       # j = 0
.p1_j:
    cmp %r13, %rcx
    jge .p1_i_inc
    
    xorpd %xmm0, %xmm0  # acc = 0
    xor %rdx, %rdx      # k = 0
.p1_k:
    cmp %r14, %rdx
    jge .p1_k_end
    
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%rbx,%rsi,8), %xmm1
    
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%r8,%rsi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .p1_k
    
.p1_k_end:
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r9,%rsi,8)
    inc %rcx
    jmp .p1_j
.p1_i_inc:
    inc %rax
    jmp .p1_i
.p1_done:
    
    # Phase 2: F = C * D (nj x nl = nj x nm * nm x nl)
    mov 48(%rbp), %r8    # r8 = D
    xor %rax, %rax       # i = 0
.p2_i:
    cmp %r13, %rax
    jge .p2_done
    xor %rcx, %rcx       # j = 0
.p2_j:
    cmp %r15, %rcx
    jge .p2_i_inc
    
    xorpd %xmm0, %xmm0  # acc = 0
    xor %rdx, %rdx      # k = 0
    mov -8(%rbp), %rsi   # rsi = nm
.p2_k:
    cmp %rsi, %rdx
    jge .p2_k_end
    
    mov %rax, %r14
    imul -8(%rbp), %r14
    add %rdx, %r14
    movsd (%r11,%r14,8), %xmm1
    
    mov %rdx, %r14
    imul %r15, %r14
    add %rcx, %r14
    movsd (%r8,%r14,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .p2_k
    
.p2_k_end:
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r10,%rsi,8)
    inc %rcx
    jmp .p2_j
.p2_i_inc:
    inc %rax
    jmp .p2_i
.p2_done:
    
    # Phase 3: G = E * F (ni x nl = ni x nj * nj x nl)
    mov 56(%rbp), %r8    # r8 = G
    xor %rax, %rax       # i = 0
.p3_i:
    cmp %r12, %rax
    jge .p3_done
    xor %rcx, %rcx       # j = 0
.p3_j:
    cmp %r15, %rcx
    jge .p3_i_inc
    
    xorpd %xmm0, %xmm0  # acc = 0
    xor %rdx, %rdx      # k = 0
.p3_k:
    cmp %r13, %rdx
    jge .p3_k_end
    
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r9,%rsi,8), %xmm1
    
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r10,%rsi,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .p3_k
    
.p3_k_end:
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd %xmm0, (%r8,%rsi,8)
    inc %rcx
    jmp .p3_j
.p3_i_inc:
    inc %rax
    jmp .p3_i
.p3_done:
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
