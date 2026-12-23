.globl mm3

.section .text

mm3:
    push %rbp
    mov %rsp, %rbp
    
    # Load stack arguments early (before modifying rsp)
    mov 8(%rbp), %r10   # A
    mov 16(%rbp), %r11  # B
    mov 24(%rbp), %r12  # F
    mov 32(%rbp), %r13  # C
    mov 40(%rbp), %r14  # D
    mov 48(%rbp), %r15  # G
    
    # Save registers
    push %rbx
    
    sub $48, %rsp
    
    # Store dimensions on stack for easy access
    # [rsp] = ni, [rsp+8] = nj, [rsp+16] = nk, [rsp+24] = nl, [rsp+32] = nm
    mov %rdi, (%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8, 32(%rsp)
    
    # === E = A * B: (ni x nk) * (nk x nj) = (ni x nj) ===
    
    xor %rax, %rax  # i = 0
.L_e_i:
    cmp (%rsp), %rax    # i < ni?
    jge .L_e_done
    
    xor %rbx, %rbx  # j = 0
.L_e_j:
    cmp 8(%rsp), %rbx   # j < nj?
    jge .L_e_j_done
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    
    xor %rcx, %rcx  # k = 0
.L_e_k:
    cmp 16(%rsp), %rcx  # k < nk?
    jge .L_e_k_done
    
    # Offset for A[i][k] = i * nk + k
    mov %rax, %rdx
    imul 16(%rsp), %rdx
    add %rcx, %rdx
    movsd (%r10, %rdx, 8), %xmm1  # A[i][k]
    
    # Offset for B[k][j] = k * nj + j
    mov %rcx, %rdx
    imul 8(%rsp), %rdx
    add %rbx, %rdx
    movsd (%r11, %rdx, 8), %xmm2  # B[k][j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_e_k
    
.L_e_k_done:
    # E[i][j] = accumulator
    mov %rax, %rdx
    imul 8(%rsp), %rdx
    add %rbx, %rdx
    movsd %xmm0, (%r9, %rdx, 8)
    
    inc %rbx
    jmp .L_e_j
    
.L_e_j_done:
    inc %rax
    jmp .L_e_i
    
.L_e_done:
    
    # === F = C * D: (nj x nm) * (nm x nl) = (nj x nl) ===
    
    xor %rax, %rax  # i = 0
.L_f_i:
    cmp 8(%rsp), %rax   # i < nj?
    jge .L_f_done
    
    xor %rbx, %rbx  # j = 0
.L_f_j:
    cmp 24(%rsp), %rbx  # j < nl?
    jge .L_f_j_done
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    
    xor %rcx, %rcx  # k = 0
.L_f_k:
    cmp 32(%rsp), %rcx  # k < nm?
    jge .L_f_k_done
    
    # Offset for C[i][k] = i * nm + k
    mov %rax, %rdx
    imul 32(%rsp), %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx, 8), %xmm1  # C[i][k]
    
    # Offset for D[k][j] = k * nl + j
    mov %rcx, %rdx
    imul 24(%rsp), %rdx
    add %rbx, %rdx
    movsd (%r14, %rdx, 8), %xmm2  # D[k][j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_f_k
    
.L_f_k_done:
    # F[i][j] = accumulator
    mov %rax, %rdx
    imul 24(%rsp), %rdx
    add %rbx, %rdx
    movsd %xmm0, (%r12, %rdx, 8)
    
    inc %rbx
    jmp .L_f_j
    
.L_f_j_done:
    inc %rax
    jmp .L_f_i
    
.L_f_done:
    
    # === G = E * F: (ni x nj) * (nj x nl) = (ni x nl) ===
    
    xor %rax, %rax  # i = 0
.L_g_i:
    cmp (%rsp), %rax    # i < ni?
    jge .L_g_done
    
    xor %rbx, %rbx  # j = 0
.L_g_j:
    cmp 24(%rsp), %rbx  # j < nl?
    jge .L_g_j_done
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    
    xor %rcx, %rcx  # k = 0
.L_g_k:
    cmp 8(%rsp), %rcx   # k < nj?
    jge .L_g_k_done
    
    # Offset for E[i][k] = i * nj + k
    mov %rax, %rdx
    imul 8(%rsp), %rdx
    add %rcx, %rdx
    movsd (%r9, %rdx, 8), %xmm1  # E[i][k]
    
    # Offset for F[k][j] = k * nl + j
    mov %rcx, %rdx
    imul 24(%rsp), %rdx
    add %rbx, %rdx
    movsd (%r12, %rdx, 8), %xmm2  # F[k][j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_g_k
    
.L_g_k_done:
    # G[i][j] = accumulator
    mov %rax, %rdx
    imul 24(%rsp), %rdx
    add %rbx, %rdx
    movsd %xmm0, (%r15, %rdx, 8)
    
    inc %rbx
    jmp .L_g_j
    
.L_g_j_done:
    inc %rax
    jmp .L_g_i
    
.L_g_done:
    
    # Restore and return
    add $48, %rsp
    pop %rbx
    
    pop %rbp
    ret
