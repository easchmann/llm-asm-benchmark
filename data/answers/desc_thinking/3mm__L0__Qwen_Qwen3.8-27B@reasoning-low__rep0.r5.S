.globl mm3
.text

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp

    # Save scalar arguments to local slots
    mov %rdi, -48(%rbp)     # ni
    mov %rsi, -56(%rbp)     # nj
    mov %rdx, -64(%rbp)     # nk
    mov %rcx, -72(%rbp)     # nl
    mov %r8,  -80(%rbp)     # nm
    mov %r9,  -88(%rbp)     # E
    # Stack args: A at 8(%rbp), B at 16(%rbp), F at 24(%rbp),
    #             C at 32(%rbp), D at 40(%rbp), G at 48(%rbp)

    # ========== E = A * B (ni x nj) ==========
    # E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    mov $0, %rax
.e1_i:
    mov -48(%rbp), %r12
    cmp %r12, %rax
    jge .e1_done

    # r8 = A + i*nk*8
    mov -64(%rbp), %r13
    imul %rax, %r13
    shl $3, %r13
    mov 8(%rbp), %r8
    add %r13, %r8

    # r10 = E + i*nj*8
    mov -56(%rbp), %r13
    imul %rax, %r13
    shl $3, %r13
    mov -88(%rbp), %r10
    add %r13, %r10

    mov $0, %rbx
.e1_j:
    mov -56(%rbp), %r13
    cmp %r13, %rbx
    jge .e1_j_done

    # r9 = B + j*8
    mov 16(%rbp), %r9
    lea (%r9, %rbx, 8), %r9

    # r11 = nj*8 (stride in B for successive k)
    mov -56(%rbp), %r11
    shl $3, %r11

    # inner loop
    xorpd %xmm0, %xmm0
    mov %r8, %r14
    mov -64(%rbp), %r15
    mov $0, %rcx
.e1_k:
    cmp %r15, %rcx
    jge .e1_k_done
    movsd (%r14), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %r14
    add %r11, %r9
    inc %rcx
    jmp .e1_k
.e1_k_done:
    movsd %xmm0, (%r10, %rbx, 8)

    inc %rbx
    jmp .e1_j
.e1_j_done:
    inc %rax
    jmp .e1_i
.e1_done:

    # ========== F = C * D (nj x nl) ==========
    # F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    mov $0, %rax
.e2_i:
    mov -56(%rbp), %r12
    cmp %r12, %rax
    jge .e2_done

    # r8 = C + i*nm*8
    mov -80(%rbp), %r13
    imul %rax, %r13
    shl $3, %r13
    mov 32(%rbp), %r8
    add %r13, %r8

    # r10 = F + i*nl*8
    mov -72(%rbp), %r13
    imul %rax, %r13
    shl $3, %r13
    mov 24(%rbp), %r10
    add %r13, %r10

    mov $0, %rbx
.e2_j:
    mov -72(%rbp), %r13
    cmp %r13, %rbx
    jge .e2_j_done

    # r9 = D + j*8
    mov 40(%rbp), %r9
    lea (%r9, %rbx, 8), %r9

    # r11 = nl*8 (stride in D)
    mov -72(%rbp), %r11
    shl $3, %r11

    # inner loop
    xorpd %xmm0, %xmm0
    mov %r8, %r14
    mov -80(%rbp), %r15
    mov $0, %rcx
.e2_k:
    cmp %r15, %rcx
    jge .e2_k_done
    movsd (%r14), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %r14
    add %r11, %r9
    inc %rcx
    jmp .e2_k
.e2_k_done:
    movsd %xmm0, (%r10, %rbx, 8)

    inc %rbx
    jmp .e2_j
.e2_j_done:
    inc %rax
    jmp .e2_i
.e2_done:

    # ========== G = E * F (ni x nl) ==========
    # G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    mov $0, %rax
.e3_i:
    mov -48(%rbp), %r12
    cmp %r12, %rax
    jge .e3_done

    # r8 = E + i*nj*8
    mov -56(%rbp), %r13
    imul %rax, %r13
    shl $3, %r13
    mov -88(%rbp), %r8
    add %r13, %r8

    # r10 = G + i*nl*8
    mov -72(%rbp), %r13
    imul %rax, %r13
    shl $3, %r13
    mov 48(%rbp), %r10
    add %r13, %r10

    mov $0, %rbx
.e3_j:
    mov -72(%rbp), %r13
    cmp %r13, %rbx
    jge .e3_j_done

    # r9 = F + j*8
    mov 24(%rbp), %r9
    lea (%r9, %rbx, 8), %r9

    # r11 = nl*8 (stride in F)
    mov -72(%rbp), %r11
    shl $3, %r11

    # inner loop
    xorpd %xmm0, %xmm0
    mov %r8, %r14
    mov -56(%rbp), %r15
    mov $0, %rcx
.e3_k:
    cmp %r15, %rcx
    jge .e3_k_done
    movsd (%r14), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %r14
    add %r11, %r9
    inc %rcx
    jmp .e3_k
.e3_k_done:
    movsd %xmm0, (%r10, %rbx, 8)

    inc %rbx
    jmp .e3_j
.e3_j_done:
    inc %rax
    jmp .e3_i
.e3_done:

    # Epilogue
    leave
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
