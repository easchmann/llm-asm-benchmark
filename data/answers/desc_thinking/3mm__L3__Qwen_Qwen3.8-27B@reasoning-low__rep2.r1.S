.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $96, %rsp

    # Local variable offsets from %rbp:
    # -56(%rbp)  = ni
    # -64(%rbp)  = nj
    # -72(%rbp)  = nk
    # -80(%rbp)  = nl
    # -88(%rbp)  = nm
    # -96(%rbp)  = E
    # -104(%rbp) = A
    # -112(%rbp) = B
    # -120(%rbp) = F
    # -128(%rbp) = C
    # -136(%rbp) = D
    # -144(%rbp) = G

    # Stack arguments (from %rbp):
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F
    # 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

    movq    %rdi, -56(%rbp)
    movq    %rsi, -64(%rbp)
    movq    %rdx, -72(%rbp)
    movq    %rcx, -80(%rbp)
    movq    %r8,  -88(%rbp)
    movq    %r9,  -96(%rbp)
    movq    16(%rbp), %r10
    movq    %r10, -104(%rbp)
    movq    24(%rbp), %r10
    movq    %r10, -112(%rbp)
    movq    32(%rbp), %r10
    movq    %r10, -120(%rbp)
    movq    40(%rbp), %r10
    movq    %r10, -128(%rbp)
    movq    48(%rbp), %r10
    movq    %r10, -136(%rbp)
    movq    56(%rbp), %r10
    movq    %r10, -144(%rbp)

    # ============================================
    # Part 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # ============================================
    movq    -56(%rbp), %r12       # ni (outer bound)
    movq    -64(%rbp), %r13       # nj (middle bound, B row stride)
    movq    -72(%rbp), %r14       # nk (inner bound)
    movq    -104(%rbp), %rbx      # A base
    movq    -112(%rbp), %r11      # B base
    movq    -96(%rbp), %rax       # E base (output)

    movq    %r13, %r15
    salq    $3, %r15              # r15 = nj * 8 (B row stride in bytes)

    xorq    %rcx, %rcx            # i = 0
.Lp1_outer:
    # rsi = &A[i][0]
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi

    xorq    %rdx, %rdx            # j = 0
.Lp1_middle:
    # r8 = &B[0][j]
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8

    xorps   %xmm0, %xmm0          # sum = 0
    xorq    %r9, %r9              # k = 0
.Lp1_inner:
    movsd   (%rsi), %xmm1
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r15, %r8
    incq    %r9
    cmpq    %r14, %r9
    jne     .Lp1_inner

    # Store E[i][j]
    movq    %rcx, %r9
    imulq   %r13, %r9
    addq    %rdx, %r9
    salq    $3, %r9
    addq    %rax, %r9
    movsd   %xmm0, (%r9)

    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Lp1_middle

    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lp1_outer

    # ============================================
    # Part 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_m C[i][m] * D[m][j]
    # ============================================
    movq    -64(%rbp), %r12       # nj (outer bound)
    movq    -80(%rbp), %r13       # nl (middle bound, D row stride)
    movq    -88(%rbp), %r14       # nm (inner bound)
    movq    -128(%rbp), %rbx      # C base
    movq    -136(%rbp), %r11      # D base
    movq    -120(%rbp), %rax      # F base (output)

    movq    %r13, %r15
    salq    $3, %r15              # r15 = nl * 8 (D row stride in bytes)

    xorq    %rcx, %rcx            # i = 0
.Lp2_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi

    xorq    %rdx, %rdx            # j = 0
.Lp2_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9              # m = 0
.Lp2_inner:
    movsd   (%rsi), %xmm1
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r15, %r8
    incq    %r9
    cmpq    %r14, %r9
    jne     .Lp2_inner

    movq    %rcx, %r9
    imulq   %r13, %r9
    addq    %rdx, %r9
    salq    $3, %r9
    addq    %rax, %r9
    movsd   %xmm0, (%r9)

    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Lp2_middle

    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lp2_outer

    # ============================================
    # Part 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # ============================================
    movq    -56(%rbp), %r12       # ni (outer bound)
    movq    -80(%rbp), %r13       # nl (middle bound, F row stride)
    movq    -64(%rbp), %r14       # nj (inner bound)
    movq    -96(%rbp), %rbx       # E base
    movq    -120(%rbp), %r11      # F base
    movq    -144(%rbp), %rax      # G base (output)

    movq    %r13, %r15
    salq    $3, %r15              # r15 = nl * 8 (F row stride in bytes)

    xorq    %rcx, %rcx            # i = 0
.Lp3_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi

    xorq    %rdx, %rdx            # j = 0
.Lp3_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9              # k = 0
.Lp3_inner:
    movsd   (%rsi), %xmm1
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r15, %r8
    incq    %r9
    cmpq    %r14, %r9
    jne     .Lp3_inner

    movq    %rcx, %r9
    imulq   %r13, %r9
    addq    %rdx, %r9
    salq    $3, %r9
    addq    %rax, %r9
    movsd   %xmm0, (%r9)

    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Lp3_middle

    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lp3_outer

    # Epilogue
    leave
    ret

.size mm3, .-mm3
