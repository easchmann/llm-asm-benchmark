    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp

    # Save arguments to stack
    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movsd   %xmm8, -40(%rbp)  # alpha
    movsd   %xmm9, -48(%rbp)  # beta

    # Load pointer arguments from the stack
    # These were on the original stack:
    # 8(%rbp)  = tmp
    # 16(%rbp) = A
    # 24(%rbp) = B
    # 32(%rbp) = C
    # 40(%rbp) = D
    movq    8(%rbp),  %r10    # r10 = tmp
    movq    16(%rbp), %r11    # r11 = A
    movq    24(%rbp), %r8     # r8  = B
    movq    32(%rbp), %r9     # r9  = C
    movq    40(%rbp), %r15    # r15 = D

    # Load dimension arguments
    movq    -8(%rbp),  %r12   # r12 = ni
    movq    -16(%rbp), %r13   # r13 = nj
    movq    -24(%rbp), %r14   # r14 = nk
    movq    -32(%rbp), %rbx   # rbx = nl

    # ============================================================
    # Phase 1: tmp = alpha * (A * B)
    # ============================================================
    xorq    %rax, %rax        # i = 0
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    # Pointers for row i
    # tmp_row = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    addq    %r10, %rcx        # rcx = &tmp[i][0]

    # A_row = A + i * nk * 8
    movq    %r14, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    addq    %r11, %rdx        # rdx = &A[i][0]

    xorq    %rbx, %rbx        # j = 0
.Lp1_j:
    cmpq    %r13, %rbx
    jge     .Lp1_next_i

    # acc = 0.0
    xorpd   %xmm0, %xmm0

    xorq    %rsi, %rsi        # k = 0
.Lp1_k:
    cmpq    %r14, %rsi
    jge     .Lp1_k_done

    # Load A[i][k]
    movsd   (%rdx,%rsi,8), %xmm1

    # Load B[k][j]
    # addr = B + (k * nj + j) * 8
    movq    %r13, %r15
    imulq   %rsi, %r15
    addq    %rbx, %r15
    salq    $3, %r15
    addq    %r8, %r15
    movsd   (%r15), %xmm2

    # acc += A[i][k] * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .Lp1_k
.Lp1_k_done:

    # tmp[i][j] = alpha * acc
    mulsd   -40(%rbp), %xmm0
    movsd   %xmm0, (%rcx,%rbx,8)

    incq    %rbx
    jmp     .Lp1_j
.Lp1_next_i:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # ============================================================
    # Phase 2: D = beta * D + tmp * C
    # ============================================================
    xorq    %rax, %rax        # i = 0
.Lp2_i:
    cmpq    %r12, %rax
    jge     .Lp2_done

    # Pointers for row i
    # tmp_row = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    addq    %r10, %rcx        # rcx = &tmp[i][0]

    # D_row = D + i * nl * 8
    movq    %rbx, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    addq    %r15, %rdx        # rdx = &D[i][0]

    xorq    %rsi, %rsi        # j = 0
.Lp2_j:
    cmpq    %rbx, %rsi
    jge     .Lp2_next_i

    # Load D[i][j] and scale by beta
    movsd   (%rdx,%rsi,8), %xmm0
    mulsd   -48(%rbp), %xmm0  # xmm0 = beta * D[i][j]

    # acc = 0.0
    xorpd   %xmm1, %xmm1

    xorq    %rdi, %rdi        # k = 0
.Lp2_k:
    cmpq    %r13, %rdi
    jge     .Lp2_k_done

    # Load tmp[i][k]
    movsd   (%rcx,%rdi,8), %xmm2

    # Load C[k][j]
    # addr = C + (k * nl + j) * 8
    movq    %rbx, %r14
    imulq   %rdi, %r14
    addq    %rsi, %r14
    salq    $3, %r14
    addq    %r9, %r14
    movsd   (%r14), %xmm3

    # acc += tmp[i][k] * C[k][j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rdi
    jmp     .Lp2_k
.Lp2_k_done:

    # D[i][j] = beta * D[i][j] + acc
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%rsi,8)

    incq    %rsi
    jmp     .Lp2_j
.Lp2_next_i:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue
    addq    $64, %rsp
    popq    %rbp
    ret

    .size mm2, .-mm2
