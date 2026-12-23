.globl mm3
.text

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $64, %rsp

    # Save sizes to callee-saved registers
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8, %rbx     # nm

    # Save pointers to local stack slots
    movq %r9, -8(%rbp)        # E
    movq 8(%rbp), -16(%rbp)   # A
    movq 16(%rbp), -24(%rbp)  # B
    movq 24(%rbp), -32(%rbp)  # F
    movq 32(%rbp), -40(%rbp)  # C
    movq 40(%rbp), -48(%rbp)  # D
    movq 48(%rbp), -56(%rbp)  # G

    # =====================================================
    # Phase 1: E = A * B
    # A: ni x nk (row stride nk), B: nk x nj (row stride nj)
    # E: ni x nj (row stride nj)
    # =====================================================
    movq -8(%rbp), %r8       # E base
    movq -16(%rbp), %r9      # A base
    movq -24(%rbp), %r10     # B base

    xorl %r11d, %r11d        # i = 0
.p1_i:
    cmpq %r12, %r11
    jge .p1_done

    # rax = &E[i][0] = r8 + i * nj * 8
    movq %r11, %rdx
    imulq %r13, %rdx
    imulq $8, %rdx
    leaq (%r8, %rdx), %rax

    # Zero row i of E
    xorl %esi, %esi
    movq %r13, %rdx
.p1_zero:
    testq %rdx, %rdx
    jz .p1_zero_done
    cmpq $4, %rdx
    jb .p1_zero_one
    vpxor %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rsi, 8)
    addq $4, %rsi
    subq $4, %rdx
    jmp .p1_zero
.p1_zero_one:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax, %rsi, 8)
    incq %rsi
    decq %rdx
    jmp .p1_zero
.p1_zero_done:

    # k-loop
    xorl %ecx, %ecx
.p1_k:
    cmpq %r14, %rcx
    jge .p1_k_done

    # xmm0 = A[i][k]
    movq %r11, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    imulq $8, %rdx
    movsd (%r9, %rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rdi = &B[k][0] = r10 + k * nj * 8
    movq %rcx, %rdx
    imulq %r13, %rdx
    imulq $8, %rdx
    leaq (%r10, %rdx), %rdi

    # j-loop, 4 at a time
    xorl %esi, %esi
    movq %r13, %rdx
    shrq $2, %rdx
.p1_j4:
    testq %rdx, %rdx
    jz .p1_j4_done
    vmulpd (%rdi, %rsi, 8), %ymm0, %ymm1
    vaddpd (%rax, %rsi, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%rax, %rsi, 8)
    addq $4, %rsi
    decq %rdx
    jmp .p1_j4
.p1_j4_done:

    # j-remainder (scalar)
    movq %r13, %rdx
    andq $3, %rdx
.p1_jrem:
    testq %rdx, %rdx
    jz .p1_jrem_done
    movsd (%rdi, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, (%rax, %rsi, 8)
    incq %rsi
    decq %rdx
    jmp .p1_jrem
.p1_jrem_done:

    incq %rcx
    jmp .p1_k
.p1_k_done:

    incq %r11
    jmp .p1_i
.p1_done:

    # =====================================================
    # Phase 2: F = C * D
    # C: nj x nm (row stride nm), D: nm x nl (row stride nl)
    # F: nj x nl (row stride nl)
    # =====================================================
    movq -32(%rbp), %r8      # F base
    movq -40(%rbp), %r9      # C base
    movq -48(%rbp), %r10     # D base

    xorl %r11d, %r11d        # i = 0
.p2_i:
    cmpq %r13, %r11
    jge .p2_done

    # rax = &F[i][0] = r8 + i * nl * 8
    movq %r11, %rdx
    imulq %r15, %rdx
    imulq $8, %rdx
    leaq (%r8, %rdx), %rax

    # Zero row i of F
    xorl %esi, %esi
    movq %r15, %rdx
.p2_zero:
    testq %rdx, %rdx
    jz .p2_zero_done
    cmpq $4, %rdx
    jb .p2_zero_one
    vpxor %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rsi, 8)
    addq $4, %rsi
    subq $4, %rdx
    jmp .p2_zero
.p2_zero_one:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax, %rsi, 8)
    incq %rsi
    decq %rdx
    jmp .p2_zero
.p2_zero_done:

    # k-loop (over nm)
    xorl %ecx, %ecx
.p2_k:
    cmpq %rbx, %rcx
    jge .p2_k_done

    # xmm0 = C[i][k] = C + (i*nm + k) * 8
    movq %r11, %rdx
    imulq %rbx, %rdx
    addq %rcx, %rdx
    imulq $8, %rdx
    movsd (%r9, %rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rdi = &D[k][0] = r10 + k * nl * 8
    movq %rcx, %rdx
    imulq %r15, %rdx
    imulq $8, %rdx
    leaq (%r10, %rdx), %rdi

    # j-loop, 4 at a time
    xorl %esi, %esi
    movq %r15, %rdx
    shrq $2, %rdx
.p2_j4:
    testq %rdx, %rdx
    jz .p2_j4_done
    vmulpd (%rdi, %rsi, 8), %ymm0, %ymm1
    vaddpd (%rax, %rsi, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%rax, %rsi, 8)
    addq $4, %rsi
    decq %rdx
    jmp .p2_j4
.p2_j4_done:

    # j-remainder (scalar)
    movq %r15, %rdx
    andq $3, %rdx
.p2_jrem:
    testq %rdx, %rdx
    jz .p2_jrem_done
    movsd (%rdi, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, (%rax, %rsi, 8)
    incq %rsi
    decq %rdx
    jmp .p2_jrem
.p2_jrem_done:

    incq %rcx
    jmp .p2_k
.p2_k_done:

    incq %r11
    jmp .p2_i
.p2_done:

    # =====================================================
    # Phase 3: G = E * F
    # E: ni x nj (row stride nj), F: nj x nl (row stride nl)
    # G: ni x nl (row stride nl)
    # =====================================================
    movq -8(%rbp), %r8       # E base
    movq -32(%rbp), %r9      # F base
    movq -56(%rbp), %r10     # G base

    xorl %r11d, %r11d        # i = 0
.p3_i:
    cmpq %r12, %r11
    jge .p3_done

    # rax = &G[i][0] = r10 + i * nl * 8
    movq %r11, %rdx
    imulq %r15, %rdx
    imulq $8, %rdx
    leaq (%r10, %rdx), %rax

    # Zero row i of G
    xorl %esi, %esi
    movq %r15, %rdx
.p3_zero:
    testq %rdx, %rdx
    jz .p3_zero_done
    cmpq $4, %rdx
    jb .p3_zero_one
    vpxor %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rsi, 8)
    addq $4, %rsi
    subq $4, %rdx
    jmp .p3_zero
.p3_zero_one:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax, %rsi, 8)
    incq %rsi
    decq %rdx
    jmp .p3_zero
.p3_zero_done:

    # k-loop (over nj)
    xorl %ecx, %ecx
.p3_k:
    cmpq %r13, %rcx
    jge .p3_k_done

    # xmm0 = E[i][k] = E + (i*nj + k) * 8
    movq %r11, %rdx
    imulq %r13, %rdx
    addq %rcx, %rdx
    imulq $8, %rdx
    movsd (%r8, %rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rdi = &F[k][0] = r9 + k * nl * 8
    movq %rcx, %rdx
    imulq %r15, %rdx
    imulq $8, %rdx
    leaq (%r9, %rdx), %rdi

    # j-loop, 4 at a time
    xorl %esi, %esi
    movq %r15, %rdx
    shrq $2, %rdx
.p3_j4:
    testq %rdx, %rdx
    jz .p3_j4_done
    vmulpd (%rdi, %rsi, 8), %ymm0, %ymm1
    vaddpd (%rax, %rsi, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%rax, %rsi, 8)
    addq $4, %rsi
    decq %rdx
    jmp .p3_j4
.p3_j4_done:

    # j-remainder (scalar)
    movq %r15, %rdx
    andq $3, %rdx
.p3_jrem:
    testq %rdx, %rdx
    jz .p3_jrem_done
    movsd (%rdi, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, (%rax, %rsi, 8)
    incq %rsi
    decq %rdx
    jmp .p3_jrem
.p3_jrem_done:

    incq %rcx
    jmp .p3_k
.p3_k_done:

    incq %r11
    jmp .p3_i
.p3_done:

    vzeroupper
    leave
    ret
