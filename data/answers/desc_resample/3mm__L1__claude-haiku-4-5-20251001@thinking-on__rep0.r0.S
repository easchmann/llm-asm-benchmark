.globl mm3
mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Save size parameters in preserved registers
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    mov %rdi, %r12    # r12 = ni
    mov %rsi, %r13    # r13 = nj
    mov %rdx, %r14    # r14 = nk
    mov %rcx, %r15    # r15 = nl
    mov %r8, %rbx     # rbx = nm
    mov %r9, %r11     # r11 = E (pointer)
    
    # Stack layout after prologue:
    # [rsp+48] = A, [rsp+56] = B, [rsp+64] = F
    # [rsp+72] = C, [rsp+80] = D, [rsp+88] = G
    
    # Compute E = A * B (ni x nk) * (nk x nj) = ni x nj
    xor %rdi, %rdi    # i = 0
.L_e_i:
    cmp %rdi, %r12
    jge .L_e_done
    
    xor %rsi, %rsi    # j = 0
.L_e_j:
    cmp %rsi, %r13
    jge .L_e_j_done
    
    xorpd %xmm0, %xmm0 # accumulator = 0
    xor %rdx, %rdx    # k = 0
.L_e_k:
    cmp %rdx, %r14
    jge .L_e_k_done
    
    # Load A[i*nk + k]
    mov %rdi, %rcx
    imul %r14, %rcx
    add %rdx, %rcx
    mov 48(%rsp), %r10 # A
    movsd (%r10, %rcx, 8), %xmm1
    
    # Load B[k*nj + j]
    mov %rdx, %rcx
    imul %r13, %rcx
    add %rsi, %rcx
    mov 56(%rsp), %r10 # B
    movsd (%r10, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_e_k
    
.L_e_k_done:
    # Store E[i*nj + j]
    mov %rdi, %rcx
    imul %r13, %rcx
    add %rsi, %rcx
    movsd %xmm0, (%r11, %rcx, 8)
    
    inc %rsi
    jmp .L_e_j
.L_e_j_done:
    inc %rdi
    jmp .L_e_i
.L_e_done:
    
    # Compute F = C * D (nj x nm) * (nm x nl) = nj x nl
    xor %rdi, %rdi    # i = 0
.L_f_i:
    cmp %rdi, %r13    # i < nj
    jge .L_f_done
    
    xor %rsi, %rsi    # j = 0
.L_f_j:
    cmp %rsi, %r15    # j < nl
    jge .L_f_j_done
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx    # k = 0
.L_f_k:
    cmp %rdx, %rbx    # k < nm
    jge .L_f_k_done
    
    # Load C[i*nm + k]
    mov %rdi, %rcx
    imul %rbx, %rcx
    add %rdx, %rcx
    mov 72(%rsp), %r10 # C
    movsd (%r10, %rcx, 8), %xmm1
    
    # Load D[k*nl + j]
    mov %rdx, %rcx
    imul %r15, %rcx
    add %rsi, %rcx
    mov 80(%rsp), %r10 # D
    movsd (%r10, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_f_k
    
.L_f_k_done:
    # Store F[i*nl + j]
    mov %rdi, %rcx
    imul %r15, %rcx
    add %rsi, %rcx
    mov 64(%rsp), %r10 # F
    movsd %xmm0, (%r10, %rcx, 8)
    
    inc %rsi
    jmp .L_f_j
.L_f_j_done:
    inc %rdi
    jmp .L_f_i
.L_f_done:
    
    # Compute G = E * F (ni x nj) * (nj x nl) = ni x nl
    xor %rdi, %rdi    # i = 0
.L_g_i:
    cmp %rdi, %r12    # i < ni
    jge .L_g_done
    
    xor %rsi, %rsi    # j = 0
.L_g_j:
    cmp %rsi, %r15    # j < nl
    jge .L_g_j_done
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx    # k = 0
.L_g_k:
    cmp %rdx, %r13    # k < nj
    jge .L_g_k_done
    
    # Load E[i*nj + k]
    mov %rdi, %rcx
    imul %r13, %rcx
    add %rdx, %rcx
    movsd (%r11, %rcx, 8), %xmm1
    
    # Load F[k*nl + j]
    mov %rdx, %rcx
    imul %r15, %rcx
    add %rsi, %rcx
    mov 64(%rsp), %r10 # F
    movsd (%r10, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_g_k
    
.L_g_k_done:
    # Store G[i*nl + j]
    mov %rdi, %rcx
    imul %r15, %rcx
    add %rsi, %rcx
    mov 88(%rsp), %r10 # G
    movsd %xmm0, (%r10, %rcx, 8)
    
    inc %rsi
    jmp .L_g_j
.L_g_j_done:
    inc %rdi
    jmp .L_g_i
.L_g_done:
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
