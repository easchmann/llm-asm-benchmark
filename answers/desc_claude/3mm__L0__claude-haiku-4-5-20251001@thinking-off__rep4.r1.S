.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F, [rbp+40] = C, [rbp+48] = D, [rbp+56] = G
    
    mov %rdi, %r12       # r12 = ni
    mov %rsi, %r13       # r13 = nj
    mov %rdx, %r14       # r14 = nk
    mov %rcx, %r15       # r15 = nl
    mov %r8, -8(%rbp)    # [rbp-8] = nm
    mov %r9, -16(%rbp)   # [rbp-16] = E
    
    mov 16(%rbp), %r8    # r8 = A
    mov 24(%rbp), %r10   # r10 = B
    mov 32(%rbp), %r11   # r11 = F
    mov 40(%rbp), %rax   # rax = C
    
    # Phase 1: E = A * B (ni x nj = ni x nk * nk x nj)
    xor %rdi, %rdi       # i = 0
.p1_i:
    cmp %r12, %rdi
    jge .p1_done
    xor %rsi, %rsi       # j = 0
.p1_j:
    cmp %r13, %rsi
    jge .p1_i_inc
    
    xorpd %xmm0, %xmm0  # acc = 0
    xor %rdx, %rdx      # k = 0
.p1_k:
    cmp %r14, %rdx
    jge .p1_k_end
    
    mov %rdi, %rcx
    imul %r14, %rcx
    add %rdx, %rcx
    movsd (%r8,%rcx,8), %xmm1
    
    mov %rdx, %rcx
    imul %r13, %rcx
    add %rsi, %rcx
    movsd (%r10,%rcx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .p1_k
    
.p1_k_end:
    mov %rdi, %rcx
    imul %r13, %rcx
    add %rsi, %rcx
    mov -16(%rbp), %r9
    movsd %xmm0, (%r9,%rcx,8)
    inc %rsi
    jmp .p1_j
.p1_i_inc:
    inc %rdi
    jmp .p1_i
.p1_done:
    
    # Phase 2: F = C * D (nj x nl = nj x nm * nm x nl)
    mov 48(%rbp), %r10   # r10 = D
    xor %rdi, %rdi       # i = 0
.p2_i:
    cmp %r13, %rdi
    jge .p2_done
    xor %rsi, %rsi       # j = 0
.p2_j:
    cmp %r15, %rsi
    jge .p2_i_inc
    
    xorpd %xmm0, %xmm0  # acc = 0
    xor %rdx, %rdx      # k = 0
    mov -8(%rbp), %rcx   # rcx = nm
.p2_k:
    cmp %rcx, %rdx
    jge .p2_k_end
    
    mov %rdi, %r8
    imul -8(%rbp), %r8
    add %rdx, %r8
    movsd (%rax,%r8,8), %xmm1
    
    mov %rdx, %r8
    imul %r15, %r8
    add %rsi, %r8
    movsd (%r10,%r8,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .p2_k
    
.p2_k_end:
    mov %rdi, %rcx
    imul %r15, %rcx
    add %rsi, %rcx
    movsd %xmm0, (%r11,%rcx,8)
    inc %rsi
    jmp .p2_j
.p2_i_inc:
    inc %rdi
    jmp .p2_i
.p2_done:
    
    # Phase 3: G = E * F (ni x nl = ni x nj * nj x nl)
    mov 56(%rbp), %r10   # r10 = G
    xor %rdi, %rdi       # i = 0
.p3_i:
    cmp %r12, %rdi
    jge .p3_done
    xor %rsi, %rsi       # j = 0
.p3_j:
    cmp %r15, %rsi
    jge .p3_i_inc
    
    xorpd %xmm0, %xmm0  # acc = 0
    xor %rdx, %rdx      # k = 0
    mov -16(%rbp), %r9
.p3_k:
    cmp %r13, %rdx
    jge .p3_k_end
    
    mov %rdi, %rcx
    imul %r13, %rcx
    add %rdx, %rcx
    movsd (%r9,%rcx,8), %xmm1
    
    mov %rdx, %rcx
    imul %r15, %rcx
    add %rsi, %rcx
    movsd (%r11,%rcx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .p3_k
    
.p3_k_end:
    mov %rdi, %rcx
    imul %r15, %rcx
    add %rsi, %rcx
    movsd %xmm0, (%r10,%rcx,8)
    inc %rsi
    jmp .p3_j
.p3_i_inc:
    inc %rdi
    jmp .p3_i
.p3_done:
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
