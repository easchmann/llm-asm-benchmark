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
    subq    $128, %rsp

    # Stack arguments (positive offsets from rbp):
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F
    # 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

    # Store all parameters in local frame (negative offsets)
    movq    %rdi, -56(%rbp)     # ni
    movq    %rsi, -64(%rbp)     # nj
    movq    %rdx, -72(%rbp)     # nk
    movq    %rcx, -80(%rbp)     # nl
    movq    %r8,  -88(%rbp)     # nm
    movq    %r9,  -96(%rbp)     # E
    movq    16(%rbp), %rax
    movq    %rax, -104(%rbp)    # A
    movq    24(%rbp), %rax
    movq    %rax, -112(%rbp)    # B
    movq    32(%rbp), %rax
    movq    %rax, -120(%rbp)    # F
    movq    40(%rbp), %rax
    movq    %rax, -128(%rbp)    # C
    movq    48(%rbp), %rax
    movq    %rax, -136(%rbp)    # D
    movq    56(%rbp), %rax
    movq    %rax, -144(%rbp)    # G

    # ============================================
    # Part 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # ============================================
    movq    -56(%rbp), %r12     # ni
    movq    -64(%rbp), %r13     # nj
    movq    -72(%rbp), %r14     # nk
    movq    -104(%rbp), %rbx    # A
    movq    -112(%rbp), %r11    # B
    movq    -96(%rbp), %rax     # E (output)

    movq    %r13, %r15
    salq    $3, %r15            # r15 = nj*8 (B row stride)

    xorq    %rcx, %rcx          # i = 0
.Lp1_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi          # &A[i][0]

    xorq    %rdx, %rdx          # j = 0
.Lp1_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8           # &B[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9            # k = 0
.Lp1_inner:
    movsd   (%rsi), %xmm1
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r15, %r8
    incq    %r9
    cmpq    %r14, %r9
    jne     .Lp1_inner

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
    movq    -64(%rbp), %r12     # nj (outer)
    movq    -80(%rbp), %r13     # nl (mid)
    movq    -88(%rbp), %r14     # nm (inner)
    movq    -128(%rbp), %rbx    # C
    movq    -136(%rbp), %r11    # D
    movq    -120(%rbp), %rax    # F (output)

    movq    %r13, %r15
    salq    $3, %r15            # r15 = nl*8 (D row stride)

    xorq    %rcx, %rcx          # i = 0
.Lp2_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi          # &C[i][0]

    xorq    %rdx, %rdx          # j = 0
.Lp2_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8           # &D[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9            # m = 0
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
    movq    -56(%rbp), %r12     # ni (outer)
    movq    -80(%rbp), %r13     # nl (mid)
    movq    -64(%rbp), %r14     # nj (inner)
    movq    -96(%rbp), %rbx     # E
    movq    -120(%rbp), %r11    # F
    movq    -144(%rbp), %rax    # G (output)

    movq    %r13, %r15
    salq    $3, %r15            # r15 = nl*8 (F row stride)

    xorq    %rcx, %rcx          # i = 0
.Lp3_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi          # &E[i][0]

    xorq    %rdx, %rdx          # j = 0
.Lp3_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8           # &F[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9            # k = 0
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
    addq    $128, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
