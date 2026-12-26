    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbx

    # Argument layout after prologue (relative to rbp):
    # The original arguments were:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %xmm8 = alpha
    # %xmm9 = beta
    # Stack args:
    # 8(%rbp)  = tmp
    # 16(%rbp) = A
    # 24(%rbp) = B
    # 32(%rbp) = C
    # 40(%rbp) = D

    # Save scalar args to stack for safekeeping
    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    movq    %rcx, -32(%rbp)     # nl
    movsd   %xmm8, -40(%rbp)    # alpha
    movsd   %xmm9, -48(%rbp)    # beta

    # Load pointers from stack into local stack slots
    movq    8(%rbp),  -56(%rbp)   # tmp
    movq    16(%rbp), -64(%rbp)   # A
    movq    24(%rbp), -72(%rbp)   # B
    movq    32(%rbp), -80(%rbp)   # C
    movq    40(%rbp), -88(%rbp)   # D

    # Load into registers
    movq    -8(%rbp),  %r12     # r12 = ni
    movq    -16(%rbp), %r13     # r13 = nj
    movq    -24(%rbp), %r14     # r14 = nk
    movq    -32(%rbp), %r15     # r15 = nl
    movq    -56(%rbp), %r10     # r10 = tmp
    movq    -64(%rbp), %r11     # r11 = A
    movq    -72(%rbp), %r8      # r8  = B
    movq    -80(%rbp), %r9      # r9  = C
    # D base is at -88(%rbp)

    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================================
    # Loop over i
    xorq    %rax, %rax          # i = 0
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    # Compute base pointers for row i
    # tmp_row_base = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    addq    %r10, %rcx          # %rcx = &tmp[i][0]

    # A_row_base = A + i * nk * 8
    movq    %r14, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    addq    %r11, %rdx          # %rdx = &A[i][0]

    # Loop over j
    xorq    %rbx, %rbx          # j = 0
.Lp1_j:
    cmpq    %r13, %rbx
    jge     .Lp1_next_i

    # Accumulator for this element
    xorpd   %xmm0, %xmm0        # acc = 0.0

    # Loop over k
    xorq    %rsi, %rsi          # k = 0 (using %rsi as scratch)
.Lp1_k:
    cmpq    %r14, %rsi
    jge     .Lp1_k_done

    # Load A[i][k]
    movsd   (%rdx,%rsi,8), %xmm1

    # Load B[k][j]
    # Address = B + (k * nj + j) * 8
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

    # Store to tmp[i][j]
    movsd   %xmm0, (%rcx,%rbx,8)

    incq    %rbx
    jmp     .Lp1_j
.Lp1_next_i:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # ============================================================
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # ============================================================
    xorq    %rax, %rax          # i = 0
.Lp2_i:
    cmpq    %r12, %rax
    jge     .Lp2_done

    # Compute base pointers for row i
    # tmp_row_base = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    addq    %r10, %rcx          # %rcx = &tmp[i][0]

    # D_row_base = D + i * nl * 8
    movq    -88(%rbp), %rdx     # D base
    movq    %r15, %r11
    imulq   %rax, %r11
    salq    $3, %r11
    addq    %rdx, %r11          # %r11 = &D[i][0]

    # Loop over j
    xorq    %rbx, %rbx          # j = 0
.Lp2_j:
    cmpq    %r15, %rbx
    jge     .Lp2_next_i

    # Load D[i][j] and scale by beta
    movsd   (%r11,%rbx,8), %xmm0
    mulsd   -48(%rbp), %xmm0    # %xmm0 = beta * D[i][j]

    # Accumulator
    xorpd   %xmm1, %xmm1        # acc = 0.0

    # Loop over k
    xorq    %rsi, %rsi          # k = 0
.Lp2_k:
    cmpq    %r13, %rsi
    jge     .Lp2_k_done

    # Load tmp[i][k]
    movsd   (%rcx,%rsi,8), %xmm2

    # Load C[k][j]
    # Address = C + (k * nl + j) * 8
    movq    %r15, %r14
    imulq   %rsi, %r14
    addq    %rbx, %r14
    salq    $3, %r14
    addq    %r9, %r14
    movsd   (%r14), %xmm3

    # acc += tmp[i][k] * C[k][j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rsi
    jmp     .Lp2_k
.Lp2_k_done:

    # D[i][j] = beta*D[i][j] + acc
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rbx,8)

    incq    %rbx
    jmp     .Lp2_j
.Lp2_next_i:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue
    popq    %rbx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
