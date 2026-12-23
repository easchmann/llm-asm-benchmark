.globl mm3
.text

mm3:
    push %rbp
    mov %rsp, %rbp
    
    # Save call-preserved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load arguments into call-preserved registers
    mov %rdi, %r12      # r12 = ni
    mov %rsi, %r13      # r13 = nj
    mov %rdx, %rbx      # rbx = nk
    # rcx = nl (keep in rcx)
    # r8 = nm (keep in r8)
    mov %r9, %r10       # r10 = E
    
    # Compute E = A * B (ni x nj matrix)
    xor %r14, %r14      # i = 0
.loop_e_i:
    cmp %r12, %r14      # i < ni?
    jge .loop_e_done
    
    xor %r15, %r15      # j = 0
.loop_e_j:
    cmp %r13, %r15      # j < nj?
    jge .loop_e_j_done
    
    pxor %xmm0, %xmm0   # sum = 0
    xor %rax, %rax      # k = 0
    
.loop_e_k:
    cmp %rbx, %rax      # k < nk?
    jge .loop_e_k_done
    
    # A[i * nk + k]
    mov %r14, %rdx
    imul %rbx, %rdx
    add %rax, %rdx
    shl $3, %rdx
    mov 16(%rbp), %rsi
    movsd (%rsi, %rdx), %xmm1
    
    # B[k * nj + j]
    mov %rax, %rdx
    imul %r13, %rdx
    add %r15, %rdx
    shl $3, %rdx
    mov 24(%rbp), %rsi
    movsd (%rsi, %rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_e_k
    
.loop_e_k_done:
    # E[i * nj + j] = sum
    mov %r14, %rdx
    imul %r13, %rdx
    add %r15, %rdx
    shl $3, %rdx
    movsd %xmm0, (%r10, %rdx)
    
    inc %r15
    jmp .loop_e_j
    
.loop_e_j_done:
    inc %r14
    jmp .loop_e_i
    
.loop_e_done:
    
    # Compute F = C * D (nj x nl matrix)
    xor %r14, %r14      # i = 0
.loop_f_i:
    cmp %r13, %r14      # i < nj?
    jge .loop_f_done
    
    xor %r15, %r15      # j = 0
.loop_f_j:
    cmp %rcx, %r15      # j < nl?
    jge .loop_f_j_done
    
    pxor %xmm0, %xmm0   # sum = 0
    xor %rax, %rax      # k = 0
    
.loop_f_k:
    cmp %r8, %rax       # k < nm?
    jge .loop_f_k_done
    
    # C[i * nm + k]
    mov %r14, %rdx
    imul %r8, %rdx
    add %rax, %rdx
    shl $3, %rdx
    mov 40(%rbp), %rsi
    movsd (%rsi, %rdx), %xmm1
    
    # D[k * nl + j]
    mov %rax, %rdx
    imul %rcx, %rdx
    add %r15, %rdx
    shl $3, %rdx
    mov 48(%rbp), %rsi
    movsd (%rsi, %rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_f_k
    
.loop_f_k_done:
    # F[i * nl + j] = sum
    mov %r14, %rdx
    imul %rcx, %rdx
    add %r15, %rdx
    shl $3, %rdx
    mov 32(%rbp), %rsi
    movsd %xmm0, (%rsi, %rdx)
    
    inc %r15
    jmp .loop_f_j
    
.loop_f_j_done:
    inc %r14
    jmp .loop_f_i
    
.loop_f_done:
    
    # Compute G = E * F (ni x nl matrix)
    xor %r14, %r14      # i = 0
.loop_g_i:
    cmp %r12, %r14      # i < ni?
    jge .loop_g_done
    
    xor %r15, %r15      # j = 0
.loop_g_j:
    cmp %rcx, %r15      # j < nl?
    jge .loop_g_j_done
    
    pxor %xmm0, %xmm0   # sum = 0
    xor %rax, %rax      # k = 0
    
.loop_g_k:
    cmp %r13, %rax      # k < nj?
    jge .loop_g_k_done
    
    # E[i * nj + k]
    mov %r14, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    shl $3, %rdx
    movsd (%r10, %rdx), %xmm1
    
    # F[k * nl + j]
    mov %rax, %rdx
    imul %rcx, %rdx
    add %r15, %rdx
    shl $3, %rdx
    mov 32(%rbp), %rsi
    movsd (%rsi, %rdx), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_g_k
    
.loop_g_k_done:
    # G[i * nl + j] = sum
    mov %r14, %rdx
    imul %rcx, %rdx
    add %r15, %rdx
    shl $3, %rdx
    mov 56(%rbp), %rsi
    movsd %xmm0, (%rsi, %rdx)
    
    inc %r15
    jmp .loop_g_j
    
.loop_g_j_done:
    inc %r14
    jmp .loop_g_i
    
.loop_g_done:
    
    # Restore registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
