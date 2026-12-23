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

    # Save all arguments to stack frame
    # 8(%rbp) = return address
    # 16(%rbp) = A (7th arg)
    # 24(%rbp) = B (8th arg)
    # 32(%rbp) = F (9th arg)
    # 40(%rbp) = C (10th arg)
    # 48(%rbp) = D (11th arg)
    # 56(%rbp) = G (12th arg)
    movq    %rdi, 128(%rbp)   # ni
    movq    %rsi, 136(%rbp)   # nj
    movq    %rdx, 144(%rbp)   # nk
    movq    %rcx, 152(%rbp)   # nl
    movq    %r8,  160(%rbp)   # nm
    movq    %r9,  168(%rbp)   # E
    movq    16(%rbp), 176(%rbp)  # A
    movq    24(%rbp), 184(%rbp)  # B
    movq    32(%rbp), 192(%rbp)  # F
    movq    40(%rbp), 200(%rbp)  # C
    movq    48(%rbp), 208(%rbp)  # D
    movq    56(%rbp), 216(%rbp)  # G

    # ============================================
    # Part 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # ============================================
    movq    128(%rbp), %r12       # ni
    movq    136(%rbp), %r13       # nj
    movq    144(%rbp), %r14       # nk
    movq    176(%rbp), %rbx       # A
    movq    184(%rbp), %r11       # B
    movq    168(%rbp), %rax       # E (output)

    movq    %r13, %r15
    salq    $3, %r15              # r15 = nj*8 (B row stride)

    xorq    %rcx, %rcx            # i
.Lp1_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi            # &A[i][0]

    xorq    %rdx, %rdx            # j
.Lp1_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8             # &B[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9              # k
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
    movq    136(%rbp), %r12       # nj (outer)
    movq    152(%rbp), %r13       # nl (mid)
    movq    160(%rbp), %r14       # nm (inner)
    movq    200(%rbp), %rbx       # C
    movq    208(%rbp), %r11       # D
    movq    192(%rbp), %rax       # F (output)

    movq    %r13, %r15
    salq    $3, %r15              # r15 = nl*8 (D row stride)

    xorq    %rcx, %rcx            # i
.Lp2_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi            # &C[i][0]

    xorq    %rdx, %rdx            # j
.Lp2_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8             # &D[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9              # m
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
    movq    128(%rbp), %r12       # ni (outer)
    movq    152(%rbp), %r13       # nl (mid)
    movq    136(%rbp), %r14       # nj (inner)
    movq    168(%rbp), %rbx       # E
    movq    192(%rbp), %r11       # F
    movq    216(%rbp), %rax       # G (output)

    movq    %r13, %r15
    salq    $3, %r15              # r15 = nl*8 (F row stride)

    xorq    %rcx, %rcx            # i
.Lp3_outer:
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    salq    $3, %rsi
    addq    %rbx, %rsi            # &E[i][0]

    xorq    %rdx, %rdx            # j
.Lp3_middle:
    movq    %rdx, %r8
    salq    $3, %r8
    addq    %r11, %r8             # &F[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r9, %r9              # k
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

    # Epilogue: restore callee-saved registers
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
