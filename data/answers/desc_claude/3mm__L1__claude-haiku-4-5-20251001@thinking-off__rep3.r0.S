.globl mm3

mm3:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, stack+8 = A, stack+16 = B, stack+24 = F, stack+32 = C, stack+40 = D, stack+48 = G
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Get pointers from stack
    mov 16(%rbp), %r10      # A
    mov 24(%rbp), %r11      # B
    mov 32(%rbp), %r12      # C
    mov 40(%rbp), %r13      # D
    mov 48(%rbp), %r14      # F
    mov 56(%rbp), %r15      # G
    
    # ni, nj, nk, nl, nm in rdi, rsi, rdx, rcx, r8
    # E in r9
    
    # First: compute E = A * B (ni x nk times nk x nj = ni x nj)
    xor %rax, %rax          # i = 0
.L_E_i:
    cmp %rax, %rdi
    jge .L_E_done
    
    xor %rbx, %rbx          # j = 0
.L_E_j:
    cmp %rbx, %rsi
    jge .L_E_j_done
    
    # E[i][j] = sum_k A[i][k] * B[k][j]
    xorpd %xmm0, %xmm0      # sum = 0
    xor %r12, %r12          # k = 0
    
.L_E_k:
    cmp %r12, %rdx
    jge .L_E_k_done
    
    # A[i][k] at r10 + (i*nk + k)*8
    mov %rax, %r13
    imul %rdx, %r13
    add %r12, %r13
    movsd (%r10, %r13, 8), %xmm1
    
    # B[k][j] at r11 + (k*nj + j)*8
    mov %r12, %r13
    imul %rsi, %r13
    add %rbx, %r13
    movsd (%r11, %r13, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r12
    jmp .L_E_k
    
.L_E_k_done:
    # E[i][j] = xmm0 at r9 + (i*nj + j)*8
    mov %rax, %r13
    imul %rsi, %r13
    add %rbx, %r13
    movsd %xmm0, (%r9, %r13, 8)
    
    inc %rbx
    jmp .L_E_j
    
.L_E_j_done:
    inc %rax
    jmp .L_E_i
    
.L_E_done:
    # Second: compute F = C * D (nj x nm times nm x nl = nj x nl)
    xor %rax, %rax          # i = 0
.L_F_i:
    cmp %rax, %rsi
    jge .L_F_done
    
    xor %rbx, %rbx          # j = 0
.L_F_j:
    cmp %rbx, %rcx
    jge .L_F_j_done
    
    # F[i][j] = sum_k C[i][k] * D[k][j]
    xorpd %xmm0, %xmm0      # sum = 0
    xor %r13, %r13          # k = 0
    
.L_F_k:
    cmp %r13, %r8
    jge .L_F_k_done
    
    # C[i][k] at r12 + (i*nm + k)*8
    mov %rax, %r10
    imul %r8, %r10
    add %r13, %r10
    movsd (%r12, %r10, 8), %xmm1
    
    # D[k][j] at r13 + (k*nl + j)*8
    mov %r13, %r10
    imul %rcx, %r10
    add %rbx, %r10
    movsd (%r13, %r10, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r13
    jmp .L_F_k
    
.L_F_k_done:
    # F[i][j] = xmm0 at r14 + (i*nl + j)*8
    mov %rax, %r10
    imul %rcx, %r10
    add %rbx, %r10
    movsd %xmm0, (%r14, %r10, 8)
    
    inc %rbx
    jmp .L_F_j
    
.L_F_j_done:
    inc %rax
    jmp .L_F_i
    
.L_F_done:
    # Third: compute G = E * F (ni x nj times nj x nl = ni x nl)
    xor %rax, %rax          # i = 0
.L_G_i:
    cmp %rax, %rdi
    jge .L_G_done
    
    xor %rbx, %rbx          # j = 0
.L_G_j:
    cmp %rbx, %rcx
    jge .L_G_j_done
    
    # G[i][j] = sum_k E[i][k] * F[k][j]
    xorpd %xmm0, %xmm0      # sum = 0
    xor %r10, %r10          # k = 0
    
.L_G_k:
    cmp %r10, %rsi
    jge .L_G_k_done
    
    # E[i][k] at r9 + (i*nj + k)*8
    mov %rax, %r13
    imul %rsi, %r13
    add %r10, %r13
    movsd (%r9, %r13, 8), %xmm1
    
    # F[k][j] at r14 + (k*nl + j)*8
    mov %r10, %r13
    imul %rcx, %r13
    add %rbx, %r13
    movsd (%r14, %r13, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .L_G_k
    
.L_G_k_done:
    # G[i][j] = xmm0 at r15 + (i*nl + j)*8
    mov %rax, %r13
    imul %rcx, %r13
    add %rbx, %r13
    movsd %xmm0, (%r15, %r13, 8)
    
    inc %rbx
    jmp .L_G_j
    
.L_G_j_done:
    inc %rax
    jmp .L_G_i
    
.L_G_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
