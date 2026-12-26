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
    subq    $96, %rsp

    # Save all parameters to local variables
    movq    %rdi, -48(%rbp)        # ni
    movq    %rsi, -56(%rbp)        # nj
    movq    %rdx, -64(%rbp)        # nk
    movq    %rcx, -72(%rbp)        # nl
    movq    %r8,  -80(%rbp)        # nm
    movq    %r9,  -88(%rbp)        # E
    movq    40(%rbp), -96(%rbp)    # A
    movq    48(%rbp), -104(%rbp)   # B
    movq    56(%rbp), -112(%rbp)   # F
    movq    64(%rbp), -120(%rbp)   # C
    movq    72(%rbp), -128(%rbp)   # D
    movq    80(%rbp), -136(%rbp)   # G

    # ============================================
    # E = A * B  (A: ni x nk, B: nk x nj, E: ni x nj)
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ============================================
    movq    -48(%rbp), %r12        # ni (outer bound)
    movq    -56(%rbp), %r13        # nj (middle bound, B stride, E cols)
    movq    -64(%rbp), %r8         # nk (inner bound, A stride)
    movq    -96(%rbp), %r14        # A base ptr
    movq    -104(%rbp), %r15       # B base ptr
    movq    -88(%rbp), %rbx        # E base ptr (output)

    movq    %r13, %r11
    salq    $3, %r11               # r11 = nj * 8 (B row stride in bytes)

    movq    $0, %rax               # i = 0
.L1_outer:
    # r9 = &A[i][0]
    movq    %rax, %r9
    imulq   %r8, %r9
    salq    $3, %r9
    addq    %r14, %r9

    movq    $0, %rdx               # j = 0
.L1_middle:
    # r10 = &B[0][j]
    movq    %rdx, %r10
    salq    $3, %r10
    addq    %r15, %r10

    xorps   %xmm0, %xmm0           # sum = 0.0
    movq    $0, %rcx               # k = 0
.L1_inner:
    movsd   (%r9), %xmm1           # xmm1 = A[i][k]
    mulsd   (%r10), %xmm1          # xmm1 *= B[k][j]
    addsd   %xmm1, %xmm0           # sum += A[i][k]*B[k][j]
    addq    $8, %r9
    addq    %r11, %r10
    incq    %rcx
    cmpq    %r8, %rcx
    jne     .L1_inner

    # Store E[i][j] = sum
    movq    %rax, %r10
    imulq   %r13, %r10             # i * nj
    addq    %rdx, %r10             # i*nj + j
    salq    $3, %r10
    addq    %rbx, %r10
    movsd   %xmm0, (%r10)

    incq    %rdx
    cmpq    %r13, %rdx
    jne     .L1_middle

    incq    %rax
    cmpq    %r12, %rax
    jne     .L1_outer

    # ============================================
    # F = C * D  (C: nj x nm, D: nm x nl, F: nj x nl)
    # F[i][j] = sum_{m=0}^{nm-1} C[i][m] * D[m][j]
    # ============================================
    movq    -56(%rbp), %r12        # nj (outer bound)
    movq    -72(%rbp), %r13        # nl (middle bound, D stride, F cols)
    movq    -80(%rbp), %r8         # nm (inner bound, C stride)
    movq    -120(%rbp), %r14       # C base ptr
    movq    -128(%rbp), %r15       # D base ptr
    movq    -112(%rbp), %rbx       # F base ptr (output)

    movq    %r13, %r11
    salq    $3, %r11               # r11 = nl * 8 (D row stride in bytes)

    movq    $0, %rax               # i = 0
.L2_outer:
    # r9 = &C[i][0]
    movq    %rax, %r9
    imulq   %r8, %r9
    salq    $3, %r9
    addq    %r14, %r9

    movq    $0, %rdx               # j = 0
.L2_middle:
    # r10 = &D[0][j]
    movq    %rdx, %r10
    salq    $3, %r10
    addq    %r15, %r10

    xorps   %xmm0, %xmm0           # sum = 0.0
    movq    $0, %rcx               # m = 0
.L2_inner:
    movsd   (%r9), %xmm1           # xmm1 = C[i][m]
    mulsd   (%r10), %xmm1          # xmm1 *= D[m][j]
    addsd   %xmm1, %xmm0           # sum += C[i][m]*D[m][j]
    addq    $8, %r9
    addq    %r11, %r10
    incq    %rcx
    cmpq    %r8, %rcx
    jne     .L2_inner

    # Store F[i][j] = sum
    movq    %rax, %r10
    imulq   %r13, %r10             # i * nl
    addq    %rdx, %r10             # i*nl + j
    salq    $3, %r10
    addq    %rbx, %r10
    movsd   %xmm0, (%r10)

    incq    %rdx
    cmpq    %r13, %rdx
    jne     .L2_middle

    incq    %rax
    cmpq    %r12, %rax
    jne     .L2_outer

    # ============================================
    # G = E * F  (E: ni x nj, F: nj x nl, G: ni x nl)
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # ============================================
    movq    -48(%rbp), %r12        # ni (outer bound)
    movq    -72(%rbp), %r13        # nl (middle bound, F stride, G cols)
    movq    -56(%rbp), %r8         # nj (inner bound, E stride)
    movq    -88(%rbp), %r14        # E base ptr
    movq    -112(%rbp), %r15       # F base ptr
    movq    -136(%rbp), %rbx       # G base ptr (output)

    movq    %r13, %r11
    salq    $3, %r11               # r11 = nl * 8 (F row stride in bytes)

    movq    $0, %rax               # i = 0
.L3_outer:
    # r9 = &E[i][0]
    movq    %rax, %r9
    imulq   %r8, %r9
    salq    $3, %r9
    addq    %r14, %r9

    movq    $0, %rdx               # j = 0
.L3_middle:
    # r10 = &F[0][j]
    movq    %rdx, %r10
    salq    $3, %r10
    addq    %r15, %r10

    xorps   %xmm0, %xmm0           # sum = 0.0
    movq    $0, %rcx               # k = 0
.L3_inner:
    movsd   (%r9), %xmm1           # xmm1 = E[i][k]
    mulsd   (%r10), %xmm1          # xmm1 *= F[k][j]
    addsd   %xmm1, %xmm0           # sum += E[i][k]*F[k][j]
    addq    $8, %r9
    addq    %r11, %r10
    incq    %rcx
    cmpq    %r8, %rcx
    jne     .L3_inner

    # Store G[i][j] = sum
    movq    %rax, %r10
    imulq   %r13, %r10             # i * nl
    addq    %rdx, %r10             # i*nl + j
    salq    $3, %r10
    addq    %rbx, %r10
    movsd   %xmm0, (%r10)

    incq    %rdx
    cmpq    %r13, %rdx
    jne     .L3_middle

    incq    %rax
    cmpq    %r12, %rax
    jne     .L3_outer

    # Epilogue
    leave
    ret

.size mm3, .-mm3
