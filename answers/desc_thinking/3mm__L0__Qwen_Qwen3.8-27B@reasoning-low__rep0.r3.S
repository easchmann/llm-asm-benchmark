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
    sub $104, %rsp

    # Save arguments
    mov %rdi, -8(%rbp)           # ni
    mov %rsi, -16(%rbp)          # nj
    mov %rdx, -24(%rbp)          # nk
    mov %rcx, -32(%rbp)          # nl
    mov %r8, -40(%rbp)           # nm
    mov %r9, -48(%rbp)           # E
    mov 16(%rbp), %r10
    mov %r10, -56(%rbp)          # A
    mov 24(%rbp), %r10
    mov %r10, -64(%rbp)          # B
    mov 32(%rbp), %r10
    mov %r10, -72(%rbp)          # F
    mov 40(%rbp), %r10
    mov %r10, -80(%rbp)          # C
    mov 48(%rbp), %r10
    mov %r10, -88(%rbp)          # D
    mov 56(%rbp), %r10
    mov %r10, -96(%rbp)          # G

    # ============================
    # E = A * B  (ni x nj)
    # E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    # ============================
    mov $0, %rax
.e_i:
    cmp -8(%rbp), %rax
    jge .e_done

    # r12 = A + i*nk*8
    mov -24(%rbp), %r12
    imul %rax, %r12
    shl $3, %r12
    add -56(%rbp), %r12

    # r14 = E + i*nj*8
    mov -16(%rbp), %r14
    imul %rax, %r14
    shl $3, %r14
    add -48(%rbp), %r14

    mov $0, %rbx
.e_j:
    cmp -16(%rbp), %rbx
    jge .e_j_done

    # r10 = B + j*8 (k=0)
    mov -64(%rbp), %r10
    lea (%r10, %rbx, 8), %r10

    # r11 = nj * 8 (stride in B for successive k)
    mov -16(%rbp), %r11
    shl $3, %r11

    xorpd %xmm0, %xmm0
    mov $0, %rcx
.e_k:
    cmp -24(%rbp), %rcx
    jge .e_k_done
    movsd (%r12), %xmm1
    movsd (%r10), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %r12
    add %r11, %r10
    inc %rcx
    jmp .e_k
.e_k_done:
    movsd %xmm0, (%r14, %rbx, 8)

    inc %rbx
    jmp .e_j
.e_j_done:
    inc %rax
    jmp .e_i
.e_done:

    # ============================
    # F = C * D  (nj x nl)
    # F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    # ============================
    mov $0, %rax
.f_i:
    cmp -16(%rbp), %rax
    jge .f_done

    # r12 = C + i*nm*8
    mov -40(%rbp), %r12
    imul %rax, %r12
    shl $3, %r12
    add -80(%rbp), %r12

    # r14 = F + i*nl*8
    mov -32(%rbp), %r14
    imul %rax, %r14
    shl $3, %r14
    add -72(%rbp), %r14

    mov $0, %rbx
.f_j:
    cmp -32(%rbp), %rbx
    jge .f_j_done

    # r10 = D + j*8 (k=0)
    mov -88(%rbp), %r10
    lea (%r10, %rbx, 8), %r10

    # r11 = nl * 8
    mov -32(%rbp), %r11
    shl $3, %r11

    xorpd %xmm0, %xmm0
    mov $0, %rcx
.f_k:
    cmp -40(%rbp), %rcx
    jge .f_k_done
    movsd (%r12), %xmm1
    movsd (%r10), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %r12
    add %r11, %r10
    inc %rcx
    jmp .f_k
.f_k_done:
    movsd %xmm0, (%r14, %rbx, 8)

    inc %rbx
    jmp .f_j
.f_j_done:
    inc %rax
    jmp .f_i
.f_done:

    # ============================
    # G = E * F  (ni x nl)
    # G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    # ============================
    mov $0, %rax
.g_i:
    cmp -8(%rbp), %rax
    jge .g_done

    # r12 = E + i*nj*8
    mov -16(%rbp), %r12
    imul %rax, %r12
    shl $3, %r12
    add -48(%rbp), %r12

    # r14 = G + i*nl*8
    mov -32(%rbp), %r14
    imul %rax, %r14
    shl $3, %r14
    add -96(%rbp), %r14

    mov $0, %rbx
.g_j:
    cmp -32(%rbp), %rbx
    jge .g_j_done

    # r10 = F + j*8 (k=0)
    mov -72(%rbp), %r10
    lea (%r10, %rbx, 8), %r10

    # r11 = nl * 8
    mov -32(%rbp), %r11
    shl $3, %r11

    xorpd %xmm0, %xmm0
    mov $0, %rcx
.g_k:
    cmp -16(%rbp), %rcx
    jge .g_k_done
    movsd (%r12), %xmm1
    movsd (%r10), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %r12
    add %r11, %r10
    inc %rcx
    jmp .g_k
.g_k_done:
    movsd %xmm0, (%r14, %rbx, 8)

    inc %rbx
    jmp .g_j
.g_j_done:
    inc %rax
    jmp .g_i
.g_done:

    # Epilogue
    add $104, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
