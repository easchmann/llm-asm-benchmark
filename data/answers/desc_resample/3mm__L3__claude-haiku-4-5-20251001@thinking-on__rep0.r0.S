.globl mm3
mm3:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save dimensions in callee-saved registers
    mov %rdi, %r12      # r12 = ni
    mov %rsi, %r13      # r13 = nj
    mov %rdx, %r14      # r14 = nk
    mov %rcx, %r15      # r15 = nl
    # r8 = nm, r9 = E
    
    # First: E = A * B (ni x nk) * (nk x nj) -> (ni x nj)
    mov 16(%rbp), %r10  # r10 = A
    mov 24(%rbp), %r11  # r11 = B
    
    xor %rax, %rax      # i = 0
.L_ab_i:
    cmp %r12, %rax
    jge .L_ab_done
    
    xor %rbx, %rbx      # j = 0
.L_ab_j:
    cmp %r13, %rbx
    jge .L_ab_next_i
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rcx, %rcx      # k = 0
    
.L_ab_k:
    cmp %r14, %rcx
    jge .L_ab_store
    
    mov %rax, %rdx
    imul %r14, %rdx     # rdx = i * nk
    add %rcx, %rdx      # rdx = i * nk + k
    movsd (%r10,%rdx,8), %xmm1  # xmm1 = A[i*nk + k]
    
    mov %rcx, %rdx
    imul %r13, %rdx     # rdx = k * nj
    add %rbx, %rdx      # rdx = k * nj + j
    movsd (%r11,%rdx,8), %xmm2  # xmm2 = B[k*nj + j]
    
    mulsd %xmm2, %xmm1  # xmm1 = xmm1 * xmm2
    addsd %xmm1, %xmm0  # xmm0 = xmm0 + xmm1
    
    inc %rcx
    jmp .L_ab_k
    
.L_ab_store:
    mov %rax, %rdx
    imul %r13, %rdx     # rdx = i * nj
    add %rbx, %rdx      # rdx = i * nj + j
    movsd %xmm0, (%r9,%rdx,8)   # E[i*nj + j] = xmm0
    
    inc %rbx
    jmp .L_ab_j
    
.L_ab_next_i:
    inc %rax
    jmp .L_ab_i
    
.L_ab_done:
    # Second: F = C * D (nj x nm) * (nm x nl) -> (nj x nl)
    mov 40(%rbp), %r10  # r10 = C
    mov 48(%rbp), %r11  # r11 = D
    mov 32(%rbp), %rsi  # rsi = F
    
    xor %rax, %rax      # i = 0
.L_cd_i:
    cmp %r13, %rax      # compare with nj
    jge .L_cd_done
    
    xor %rbx, %rbx      # j = 0
.L_cd_j:
    cmp %r15, %rbx      # compare with nl
    jge .L_cd_next_i
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rcx, %rcx      # k = 0
    
.L_cd_k:
    cmp %r8, %rcx       # compare with nm
    jge .L_cd_store
    
    mov %rax, %rdx
    imul %r8, %rdx      # rdx = i * nm
    add %rcx, %rdx      # rdx = i * nm + k
    movsd (%r10,%rdx,8), %xmm1  # xmm1 = C[i*nm + k]
    
    mov %rcx, %rdx
    imul %r15, %rdx     # rdx = k * nl
    add %rbx, %rdx      # rdx = k * nl + j
    movsd (%r11,%rdx,8), %xmm2  # xmm2 = D[k*nl + j]
    
    mulsd %xmm2, %xmm1  # xmm1 = xmm1 * xmm2
    addsd %xmm1, %xmm0  # xmm0 = xmm0 + xmm1
    
    inc %rcx
    jmp .L_cd_k
    
.L_cd_store:
    mov %rax, %rdx
    imul %r15, %rdx     # rdx = i * nl
    add %rbx, %rdx      # rdx = i * nl + j
    movsd %xmm0, (%rsi,%rdx,8)  # F[i*nl + j] = xmm0
    
    inc %rbx
    jmp .L_cd_j
    
.L_cd_next_i:
    inc %rax
    jmp .L_cd_i
    
.L_cd_done:
    # Third: G = E * F (ni x nj) * (nj x nl) -> (ni x nl)
    mov %r9, %r10       # r10 = E
    mov 32(%rbp), %r11  # r11 = F
    mov 56(%rbp), %rsi  # rsi = G
    
    xor %rax, %rax      # i = 0
.L_ef_i:
    cmp %r12, %rax      # compare with ni
    jge .L_ef_done
    
    xor %rbx, %rbx      # j = 0
.L_ef_j:
    cmp %r15, %rbx      # compare with nl
    jge .L_ef_next_i
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rcx, %rcx      # k = 0
    
.L_ef_k:
    cmp %r13, %rcx      # compare with nj
    jge .L_ef_store
    
    mov %rax, %rdx
    imul %r13, %rdx     # rdx = i * nj
    add %rcx, %rdx      # rdx = i * nj + k
    movsd (%r10,%rdx,8), %xmm1  # xmm1 = E[i*nj + k]
    
    mov %rcx, %rdx
    imul %r15, %rdx     # rdx = k * nl
    add %rbx, %rdx      # rdx = k * nl + j
    movsd (%r11,%rdx,8), %xmm2  # xmm2 = F[k*nl + j]
    
    mulsd %xmm2, %xmm1  # xmm1 = xmm1 * xmm2
    addsd %xmm1, %xmm0  # xmm0 = xmm0 + xmm1
    
    inc %rcx
    jmp .L_ef_k
    
.L_ef_store:
    mov %rax, %rdx
    imul %r15, %rdx     # rdx = i * nl
    add %rbx, %rdx      # rdx = i * nl + j
    movsd %xmm0, (%rsi,%rdx,8)  # G[i*nl + j] = xmm0
    
    inc %rbx
    jmp .L_ef_j
    
.L_ef_next_i:
    inc %rax
    jmp .L_ef_i
    
.L_ef_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
