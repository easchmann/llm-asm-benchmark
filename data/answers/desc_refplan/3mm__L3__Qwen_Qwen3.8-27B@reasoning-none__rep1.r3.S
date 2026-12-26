.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save ni since we'll need it later (rdi will be clobbered)
    pushq %rdi

    # Stack layout (rsp-relative):
    #   8(%rsp)   = ni (saved)
    #   64(%rsp)  = A
    #   72(%rsp)  = B
    #   80(%rsp)  = F
    #   88(%rsp)  = C
    #   96(%rsp)  = D
    #   104(%rsp) = G
    # Registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    movq 64(%rsp), %r11    # A
    movq 72(%rsp), %r12    # B
    movq 80(%rsp), %r10    # F
    movq 88(%rsp), %r13    # C
    movq 96(%rsp), %r14    # D
    movq 104(%rsp), %r15   # G

    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0.0

    # ===== Product 1: E = A * B =====
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # p = ni (rdi), inner = nk (rdx), q = nj (rsi)

    movq %rdi, %rax        # i = 0 (use rax as i counter)
.Lp1_i:
    cmpq %rdi, %rax
    jge .Lp1_done

    # E row pointer: E + i * nj * 8
    movq %rax, %rbx
    imulq %rsi, %rbx
    leaq (%r9, %rbx, 8), %r13    # r13 = &E[i][0]

    # A row pointer: A + i * nk * 8
    movq %rax, %rbx
    imulq %rdx, %rbx
    leaq (%r11, %rbx, 8), %r14   # r14 = &A[i][0]

    # Zero E row i (nj doubles)
    movq %rsi, %rbx
    andq $-4, %rbx
    leaq (%r13, %rbx, 8), %rbp
    movq %r13, %rax
.Lp1_zvec:
    cmpq %rbp, %rax
    jae .Lp1_zdone
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    jmp .Lp1_zvec
.Lp1_zdone:
    movq %rsi, %rbx
    andq $3, %rbx
.Lp1_zs:
    testq %rbx, %rbx
    jle .Lp1_zdones
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %rbx
    jmp .Lp1_zs
.Lp1_zdones:

    xorq %rbx, %rbx            # k = 0
.Lp1_k:
    cmpq %rdx, %rbx            # k < nk?
    jge .Lp1_kdone

    # B row k pointer: B + k * nj * 8
    movq %rbx, %rax
    imulq %rsi, %rax
    leaq (%r12, %rax, 8), %rax  # rax = &B[k][0]

    vbroadcastsd 0(%r14, %rbx, 8), %ymm1

    movq %rsi, %rbp
    andq $-4, %rbp
    leaq (%r13, %rbp, 8), %r15
    movq %r13, %rcx
    movq %rax, %r10
.Lp1_jvec:
    cmpq %r15, %rcx
    jae .Lp1_jsc
    vmovupd (%r10), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%rcx), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq $32, %rcx
    addq $32, %r10
    jmp .Lp1_jvec
.Lp1_jsc:
    movq %rsi, %rbp
    andq $3, %rbp
.Lp1_jst:
    testq %rbp, %rbp
    jle .Lp1_jsdone
    movsd (%r10), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd (%rcx), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    addq $8, %rcx
    addq $8, %r10
    decq %rbp
    jmp .Lp1_jst
.Lp1_jsdone:

    incq %rbx
    jmp .Lp1_k
.Lp1_kdone:

    incq %rax
    jmp .Lp1_i
.Lp1_done:

    # Restore A base (r11 may have been clobbered)
    movq 64(%rsp), %r11

    # ===== Product 2: F = C * D =====
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # p = nj (rsi), inner = nm (r8), q = nl (rcx)

    movq $0, %rax             # i = 0
.Lp2_i:
    cmpq %rsi, %rax
    jge .Lp2_done

    # F row pointer: F + i * nl * 8
    movq %rax, %rbx
    imulq %rcx, %rbx
    leaq (%r10, %rbx, 8), %r11    # r11 = &F[i][0]

    # C row pointer: C + i * nm * 8
    movq %rax, %rbx
    imulq %r8, %rbx
    leaq (%r13, %rbx, 8), %r12    # r12 = &C[i][0]

    # Zero F row i (nl doubles)
    movq %rcx, %rbx
    andq $-4, %rbx
    leaq (%r11, %rbx, 8), %rbp
    movq %r11, %rax
.Lp2_zvec:
    cmpq %rbp, %rax
    jae .Lp2_zdone
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    jmp .Lp2_zvec
.Lp2_zdone:
    movq %rcx, %rbx
    andq $3, %rbx
.Lp2_zs:
    testq %rbx, %rbx
    jle .Lp2_zdones
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %rbx
    jmp .Lp2_zs
.Lp2_zdones:

    xorq %rbx, %rbx            # k = 0
.Lp2_k:
    cmpq %r8, %rbx             # k < nm?
    jge .Lp2_kdone

    # D row k pointer: D + k * nl * 8
    movq %rbx, %rax
    imulq %rcx, %rax
    leaq (%r14, %rax, 8), %rax  # rax = &D[k][0]

    vbroadcastsd 0(%r12, %rbx, 8), %ymm1

    movq %rcx, %rbp
    andq $-4, %rbp
    leaq (%r11, %rbp, 8), %r15
    movq %r11, %rcx
    movq %rax, %r10
.Lp2_jvec:
    cmpq %r15, %rcx
    jae .Lp2_jsc
    vmovupd (%r10), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%rcx), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq $32, %rcx
    addq $32, %r10
    jmp .Lp2_jvec
.Lp2_jsc:
    movq %rcx, %rbp
    andq $3, %rbp
.Lp2_jst:
    testq %rbp, %rbp
    jle .Lp2_jsdone
    movsd (%r10), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd (%rcx), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    addq $8, %rcx
    addq $8, %r10
    decq %rbp
    jmp .Lp2_jst
.Lp2_jsdone:

    incq %rbx
    jmp .Lp2_k
.Lp2_kdone:

    incq %rax
    jmp .Lp2_i
.Lp2_done:

    # Restore D base
    movq 96(%rsp), %r14

    # ===== Product 3: G = E * F =====
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # p = ni (rdi), inner = nj (rsi), q = nl (rcx)

    # Reload E, F, G bases
    # E is in r9, F in r10, G in r15
    movq $0, %rax             # i = 0
.Lp3_i:
    cmpq %rdi, %rax
    jge .Lp3_done

    # G row pointer: G + i * nl * 8
    movq %rax, %rbx
    imulq %rcx, %rbx
    leaq (%r15, %rbx, 8), %r11    # r11 = &G[i][0]

    # E row pointer: E + i * nj * 8
    movq %rax, %rbx
    imulq %rsi, %rbx
    leaq (%r9, %rbx, 8), %r12     # r12 = &E[i][0]

    # Zero G row i (nl doubles)
    movq %rcx, %rbx
    andq $-4, %rbx
    leaq (%r11, %rbx, 8), %rbp
    movq %r11, %rax
.Lp3_zvec:
    cmpq %rbp, %rax
    jae .Lp3_zdone
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    jmp .Lp3_zvec
.Lp3_zdone:
    movq %rcx, %rbx
    andq $3, %rbx
.Lp3_zs:
    testq %rbx, %rbx
    jle .Lp3_zdones
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %rbx
    jmp .Lp3_zs
.Lp3_zdones:

    xorq %rbx, %rbx            # k = 0
.Lp3_k:
    cmpq %rsi, %rbx            # k < nj?
    jge .Lp3_kdone

    # F row k pointer: F + k * nl * 8
    movq %rbx, %rax
    imulq %rcx, %rax
    leaq (%r10, %rax, 8), %rax  # rax = &F[k][0]

    vbroadcastsd 0(%r12, %rbx, 8), %ymm1

    movq %rcx, %rbp
    andq $-4, %rbp
    leaq (%r11, %rbp, 8), %r15
    movq %r11, %rcx
    movq %rax, %r10
.Lp3_jvec:
    cmpq %r15, %rcx
    jae .Lp3_jsc
    vmovupd (%r10), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%rcx), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq $32, %rcx
    addq $32, %r10
    jmp .Lp3_jvec
.Lp3_jsc:
    movq %rcx, %rbp
    andq $3, %rbp
.Lp3_jst:
    testq %rbp, %rbp
    jle .Lp3_jsdone
    movsd (%r10), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd (%rcx), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    addq $8, %rcx
    addq $8, %r10
    decq %rbp
    jmp .Lp3_jst
.Lp3_jsdone:

    incq %rbx
    jmp .Lp3_k
.Lp3_kdone:

    incq %rax
    jmp .Lp3_i
.Lp3_done:

    popq %rdi                 # restore ni (not strictly needed but for cleanliness)
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
