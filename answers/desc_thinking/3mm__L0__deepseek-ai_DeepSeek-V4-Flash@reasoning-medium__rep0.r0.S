.text
.globl mm3
mm3:
    # Prologue
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments
    movq %rdi, %r12     # ni
    movq %rsi, %r13     # nj
    movq %rdx, %r14     # nk
    movq %rcx, %r15     # nl
    movq %r8, %rbx      # nm

    # Load stack arguments into local slots
    movq 120(%rsp), %rax
    movq %rax, 0(%rsp)   # A
    movq 128(%rsp), %rax
    movq %rax, 8(%rsp)   # B
    movq 136(%rsp), %rax
    movq %rax, 16(%rsp)  # F
    movq 144(%rsp), %rax
    movq %rax, 24(%rsp)  # C
    movq 152(%rsp), %rax
    movq %rax, 32(%rsp)  # D
    movq 160(%rsp), %rax
    movq %rax, 40(%rsp)  # G
    movq %r9, 48(%rsp)   # E

    # ================= E = A * B =================
    # A: ni x nk, B: nk x nj, E: ni x nj
    movq 0(%rsp), %rax   # A
    movq 8(%rsp), %rdx   # B
    movq 48(%rsp), %rsi  # E

    xorq %r8, %r8        # i = 0
.L_E_i_loop:
    cmpq %r12, %r8
    jge .L_E_end

    # row offset i*nj
    movq %r8, %r9
    imulq %r13, %r9
    leaq (%rsi,%r9,8), %r10   # r10 = &E[i][0]

    # zero row
    xorq %r11, %r11
.L_E_zero:
    cmpq %r13, %r11
    jge .L_E_zero_done
    movq $0, (%r10,%r11,8)
    incq %r11
    jmp .L_E_zero
.L_E_zero_done:

    # k loop (nk)
    xorq %rcx, %rcx      # k = 0
.L_E_k_loop:
    cmpq %r14, %rcx
    jge .L_E_k_done

    # a = A[i*nk + k]
    movq %r8, %rdi
    imulq %r14, %rdi
    addq %rcx, %rdi
    movsd (%rax,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # inner j loop (nj), vectorised by 4
    xorq %r11, %r11      # j = 0
.L_E_j_vec:
    leaq 3(%r11), %rdi
    cmpq %r13, %rdi
    jge .L_E_j_vec_done

    # B[k][j..j+3]
    movq %rcx, %rdi
    imulq %r13, %rdi
    addq %r11, %rdi
    vmovupd (%rdx,%rdi,8), %ymm1

    # E[i][j..j+3]
    vmovupd (%r10,%r11,8), %ymm2

    vmulpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    vmovupd %ymm2, (%r10,%r11,8)

    addq $4, %r11
    jmp .L_E_j_vec
.L_E_j_vec_done:

    # scalar remainder
.L_E_j_scalar:
    cmpq %r13, %r11
    jge .L_E_j_scalar_done

    movq %rcx, %rdi
    imulq %r13, %rdi
    addq %r11, %rdi
    movsd (%rdx,%rdi,8), %xmm1
    movsd (%r10,%r11,8), %xmm2
    vmovapd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%r11,8)

    incq %r11
    jmp .L_E_j_scalar
.L_E_j_scalar_done:

    incq %rcx
    jmp .L_E_k_loop
.L_E_k_done:
    incq %r8
    jmp .L_E_i_loop
.L_E_end:

    # ================= F = C * D =================
    # C: nj x nm, D: nm x nl, F: nj x nl
    movq 24(%rsp), %rax   # C
    movq 32(%rsp), %rdx   # D
    movq 16(%rsp), %rsi   # F

    xorq %r8, %r8        # i = 0 (over nj)
.L_F_i_loop:
    cmpq %r13, %r8
    jge .L_F_end

    # row offset i*nl
    movq %r8, %r9
    imulq %r15, %r9
    leaq (%rsi,%r9,8), %r10   # r10 = &F[i][0]

    # zero row
    xorq %r11, %r11
.L_F_zero:
    cmpq %r15, %r11
    jge .L_F_zero_done
    movq $0, (%r10,%r11,8)
    incq %r11
    jmp .L_F_zero
.L_F_zero_done:

    # k loop (nm)
    xorq %rcx, %rcx      # k = 0
.L_F_k_loop:
    cmpq %rbx, %rcx
    jge .L_F_k_done

    # a = C[i*nm + k]
    movq %r8, %rdi
    imulq %rbx, %rdi
    addq %rcx, %rdi
    movsd (%rax,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # inner j loop (nl), vectorised by 4
    xorq %r11, %r11      # j = 0
.L_F_j_vec:
    leaq 3(%r11), %rdi
    cmpq %r15, %rdi
    jge .L_F_j_vec_done

    # D[k][j..j+3]
    movq %rcx, %rdi
    imulq %r15, %rdi
    addq %r11, %rdi
    vmovupd (%rdx,%rdi,8), %ymm1

    # F[i][j..j+3]
    vmovupd (%r10,%r11,8), %ymm2

    vmulpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    vmovupd %ymm2, (%r10,%r11,8)

    addq $4, %r11
    jmp .L_F_j_vec
.L_F_j_vec_done:

    # scalar remainder
.L_F_j_scalar:
    cmpq %r15, %r11
    jge .L_F_j_scalar_done

    movq %rcx, %rdi
    imulq %r15, %rdi
    addq %r11, %rdi
    movsd (%rdx,%rdi,8), %xmm1
    movsd (%r10,%r11,8), %xmm2
    vmovapd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%r11,8)

    incq %r11
    jmp .L_F_j_scalar
.L_F_j_scalar_done:

    incq %rcx
    jmp .L_F_k_loop
.L_F_k_done:
    incq %r8
    jmp .L_F_i_loop
.L_F_end:

    # ================= G = E * F =================
    # E: ni x nj, F: nj x nl, G: ni x nl
    movq 48(%rsp), %rax   # E
    movq 16(%rsp), %rdx   # F
    movq 40(%rsp), %rsi   # G

    xorq %r8, %r8        # i = 0 (over ni)
.L_G_i_loop:
    cmpq %r12, %r8
    jge .L_G_end

    # row offset i*nl
    movq %r8, %r9
    imulq %r15, %r9
    leaq (%rsi,%r9,8), %r10   # r10 = &G[i][0]

    # zero row
    xorq %r11, %r11
.L_G_zero:
    cmpq %r15, %r11
    jge .L_G_zero_done
    movq $0, (%r10,%r11,8)
    incq %r11
    jmp .L_G_zero
.L_G_zero_done:

    # k loop (nj)
    xorq %rcx, %rcx      # k = 0
.L_G_k_loop:
    cmpq %r13, %rcx
    jge .L_G_k_done

    # a = E[i*nj + k]
    movq %r8, %rdi
    imulq %r13, %rdi
    addq %rcx, %rdi
    movsd (%rax,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # inner j loop (nl), vectorised by 4
    xorq %r11, %r11      # j = 0
.L_G_j_vec:
    leaq 3(%r11), %rdi
    cmpq %r15, %rdi
    jge .L_G_j_vec_done

    # F[k][j..j+3]
    movq %rcx, %rdi
    imulq %r15, %rdi
    addq %r11, %rdi
    vmovupd (%rdx,%rdi,8), %ymm1

    # G[i][j..j+3]
    vmovupd (%r10,%r11,8), %ymm2

    vmulpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    vmovupd %ymm2, (%r10,%r11,8)

    addq $4, %r11
    jmp .L_G_j_vec
.L_G_j_vec_done:

    # scalar remainder
.L_G_j_scalar:
    cmpq %r15, %r11
    jge .L_G_j_scalar_done

    movq %rcx, %rdi
    imulq %r15, %rdi
    addq %r11, %rdi
    movsd (%rdx,%rdi,8), %xmm1
    movsd (%r10,%r11,8), %xmm2
    vmovapd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%r11,8)

    incq %r11
    jmp .L_G_j_scalar
.L_G_j_scalar_done:

    incq %rcx
    jmp .L_G_k_loop
.L_G_k_done:
    incq %r8
    jmp .L_G_i_loop
.L_G_end:

    # Cleanup
    vzeroupper
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
