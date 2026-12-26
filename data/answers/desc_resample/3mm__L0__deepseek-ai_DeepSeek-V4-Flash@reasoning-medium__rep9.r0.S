.globl mm3
.type mm3, @function

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Save size arguments in callee-saved registers
    mov %rdi, %rbx   # ni
    mov %rsi, %rbp   # nj
    mov %rdx, %r12   # nk
    mov %rcx, %r13   # nl
    mov %r8, %r14    # nm
    mov %r9, %r15    # E

    # ---- Compute E = A * B (ni x nk by nk x nj) ----
    mov 56(%rsp), %r8   # A
    mov 64(%rsp), %r9   # B

    xor %edi, %edi          # i = 0
.L_E_i:
    cmp %rbx, %rdi
    jge .L_E_done
    xor %esi, %esi          # j = 0
.L_E_j:
    cmp %rbp, %rsi
    jge .L_E_j_end
    xorpd %xmm0, %xmm0      # sum = 0
    xor %edx, %edx          # k = 0
.L_E_k:
    cmp %r12, %rdx
    jge .L_E_k_end
    # A[i*nk + k]
    mov %rdi, %rax
    imul %r12, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r8,%rax), %xmm1
    # B[k*nj + j]
    mov %rdx, %rax
    imul %rbp, %rax
    add %rsi, %rax
    shl $3, %rax
    movsd (%r9,%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .L_E_k
.L_E_k_end:
    # E[i*nj + j] = sum
    mov %rdi, %rax
    imul %rbp, %rax
    add %rsi, %rax
    shl $3, %rax
    movsd %xmm0, (%r15,%rax)
    inc %rsi
    jmp .L_E_j
.L_E_j_end:
    inc %rdi
    jmp .L_E_i
.L_E_done:

    # ---- Compute F = C * D (nj x nm by nm x nl) ----
    mov 80(%rsp), %r8   # C
    mov 88(%rsp), %r9   # D
    mov 72(%rsp), %r10  # F

    xor %edi, %edi          # i = 0
.L_F_i:
    cmp %rbp, %rdi
    jge .L_F_done
    xor %esi, %esi          # j = 0
.L_F_j:
    cmp %r13, %rsi
    jge .L_F_j_end
    xorpd %xmm0, %xmm0      # sum = 0
    xor %edx, %edx          # k = 0
.L_F_k:
    cmp %r14, %rdx
    jge .L_F_k_end
    # C[i*nm + k]
    mov %rdi, %rax
    imul %r14, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r8,%rax), %xmm1
    # D[k*nl + j]
    mov %rdx, %rax
    imul %r13, %rax
    add %rsi, %rax
    shl $3, %rax
    movsd (%r9,%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .L_F_k
.L_F_k_end:
    # F[i*nl + j] = sum
    mov %rdi, %rax
    imul %r13, %rax
    add %rsi, %rax
    shl $3, %rax
    movsd %xmm0, (%r10,%rax)
    inc %rsi
    jmp .L_F_j
.L_F_j_end:
    inc %rdi
    jmp .L_F_i
.L_F_done:

    # ---- Compute G = E * F (ni x nj by nj x nl) ----
    mov 72(%rsp), %r8   # F
    mov 96(%rsp), %r9   # G

    xor %edi, %edi          # i = 0
.L_G_i:
    cmp %rbx, %rdi
    jge .L_G_done
    xor %esi, %esi          # j = 0
.L_G_j:
    cmp %r13, %rsi
    jge .L_G_j_end
    xorpd %xmm0, %xmm0      # sum = 0
    xor %edx, %edx          # k = 0
.L_G_k:
    cmp %rbp, %rdx
    jge .L_G_k_end
    # E[i*nj + k]
    mov %rdi, %rax
    imul %rbp, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r15,%rax), %xmm1
    # F[k*nl + j]
    mov %rdx, %rax
    imul %r13, %rax
    add %rsi, %rax
    shl $3, %rax
    movsd (%r8,%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .L_G_k
.L_G_k_end:
    # G[i*nl + j] = sum
    mov %rdi, %rax
    imul %r13, %rax
    add %rsi, %rax
    shl $3, %rax
    movsd %xmm0, (%r9,%rax)
    inc %rsi
    jmp .L_G_j
.L_G_j_end:
    inc %rdi
    jmp .L_G_i
.L_G_done:

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
