.text
.globl mm3

mm3:
    # Arguments in registers and stack:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rbp+16] = A, [rbp+24] = B, [rbp+32] = F
    # [rbp+40] = C, [rbp+48] = D, [rbp+56] = G

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save dimensions in callee-saved registers
    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    mov %rcx, %r15        # r15 = nl
    # r8 = nm, r9 = E (already in place)

    # ===== Compute E = A * B (ni x nj) =====
    xor %r10, %r10        # i = 0
loop_i_AB:
    cmp %r12, %r10
    jge end_AB

    xor %r11, %r11        # j = 0
loop_j_AB:
    cmp %r13, %r11
    jge next_i_AB

    xorpd %xmm0, %xmm0    # E[i,j] = 0

    xor %rbx, %rbx        # k = 0
loop_k_AB:
    cmp %r14, %rbx
    jge store_E

    # Load A[i,k]
    mov 16(%rbp), %rax    # rax = A
    mov %r10, %rcx
    imul %r14, %rcx       # rcx = i * nk
    add %rbx, %rcx        # rcx = i * nk + k
    imul $8, %rcx
    add %rcx, %rax
    movsd (%rax), %xmm1   # xmm1 = A[i,k]

    # Load B[k,j]
    mov 24(%rbp), %rax    # rax = B
    mov %rbx, %rcx
    imul %r13, %rcx       # rcx = k * nj
    add %r11, %rcx        # rcx = k * nj + j
    imul $8, %rcx
    add %rcx, %rax
    movsd (%rax), %xmm2   # xmm2 = B[k,j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rbx
    jmp loop_k_AB

store_E:
    mov %r9, %rax         # rax = E
    mov %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd %xmm0, (%rax)   # E[i,j] = xmm0

    inc %r11
    jmp loop_j_AB

next_i_AB:
    inc %r10
    jmp loop_i_AB

end_AB:
    # ===== Compute F = C * D (nj x nl) =====
    xor %r10, %r10        # i = 0
loop_i_CD:
    cmp %r13, %r10
    jge end_CD

    xor %r11, %r11        # j = 0
loop_j_CD:
    cmp %r15, %r11
    jge next_i_CD

    xorpd %xmm0, %xmm0    # F[i,j] = 0

    xor %rbx, %rbx        # k = 0
loop_k_CD:
    cmp %r8, %rbx
    jge store_F

    # Load C[i,k]
    mov 40(%rbp), %rax    # rax = C
    mov %r10, %rcx
    imul %r8, %rcx        # rcx = i * nm
    add %rbx, %rcx        # rcx = i * nm + k
    imul $8, %rcx
    add %rcx, %rax
    movsd (%rax), %xmm1   # xmm1 = C[i,k]

    # Load D[k,j]
    mov 48(%rbp), %rax    # rax = D
    mov %rbx, %rcx
    imul %r15, %rcx       # rcx = k * nl
    add %r11, %rcx        # rcx = k * nl + j
    imul $8, %rcx
    add %rcx, %rax
    movsd (%rax), %xmm2   # xmm2 = D[k,j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rbx
    jmp loop_k_CD

store_F:
    mov 32(%rbp), %rax    # rax = F
    mov %r10, %rcx
    imul %r15, %rcx
    add %r11, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd %xmm0, (%rax)   # F[i,j] = xmm0

    inc %r11
    jmp loop_j_CD

next_i_CD:
    inc %r10
    jmp loop_i_CD

end_CD:
    # ===== Compute G = E * F (ni x nl) =====
    xor %r10, %r10        # i = 0
loop_i_EF:
    cmp %r12, %r10
    jge end_EF

    xor %r11, %r11        # j = 0
loop_j_EF:
    cmp %r15, %r11
    jge next_i_EF

    xorpd %xmm0, %xmm0    # G[i,j] = 0

    xor %rbx, %rbx        # k = 0
loop_k_EF:
    cmp %r13, %rbx
    jge store_G

    # Load E[i,k]
    mov %r9, %rax         # rax = E
    mov %r10, %rcx
    imul %r13, %rcx       # rcx = i * nj
    add %rbx, %rcx        # rcx = i * nj + k
    imul $8, %rcx
    add %rcx, %rax
    movsd (%rax), %xmm1   # xmm1 = E[i,k]

    # Load F[k,j]
    mov 32(%rbp), %rax    # rax = F
    mov %rbx, %rcx
    imul %r15, %rcx       # rcx = k * nl
    add %r11, %rcx        # rcx = k * nl + j
    imul $8, %rcx
    add %rcx, %rax
    movsd (%rax), %xmm2   # xmm2 = F[k,j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rbx
    jmp loop_k_EF

store_G:
    mov 56(%rbp), %rax    # rax = G
    mov %r10, %rcx
    imul %r15, %rcx
    add %r11, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd %xmm0, (%rax)   # G[i,j] = xmm0

    inc %r11
    jmp loop_j_EF

next_i_EF:
    inc %r10
    jmp loop_i_EF

end_EF:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
