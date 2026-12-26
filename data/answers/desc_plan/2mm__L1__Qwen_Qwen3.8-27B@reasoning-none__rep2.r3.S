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

    # Argument layout after prologue (relative to rbp):
    # 8(%rbp)  = tmp
    # 16(%rbp) = A
    # 24(%rbp) = B
    # 32(%rbp) = C
    # 40(%rbp) = D

    # Register arguments (still in caller-saved regs):
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %xmm8 = alpha, %xmm9 = beta

    # Save to stack for safekeeping
    movq    %rdi,  -8(%rbp)     # ni
    movq    %rsi,  -16(%rbp)    # nj
    movq    %rdx,  -24(%rbp)    # nk
    movq    %rcx,  -32(%rbp)    # nl
    movsd   %xmm8, -40(%rbp)    # alpha
    movsd   %xmm9, -48(%rbp)    # beta
    movq    8(%rbp),   -56(%rbp)   # tmp
    movq    16(%rbp),  -64(%rbp)   # A
    movq    24(%rbp),  -72(%rbp)   # B
    movq    32(%rbp),  -80(%rbp)   # C
    movq    40(%rbp),  -88(%rbp)   # D

    # Load into callee-saved / available registers
    # We'll use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # r10 = tmp base
    # r11 = A base
    # r8  = B base
    # r9  = C base
    # D base will be loaded on the fly in phase 2

    movq    -8(%rbp),  %r12     # ni
    movq    -16(%rbp), %r13     # nj
    movq    -24(%rbp), %r14     # nk
    movq    -32(%rbp), %r15     # nl
    movq    -56(%rbp), %r10     # tmp
    movq    -64(%rbp), %r11     # A
    movq    -72(%rbp), %r8      # B
    movq    -80(%rbp), %r9      # C

    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================================
    movq    $0, %rax            # i = 0
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    # Compute pointers for row i
    # tmp_row = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    addq    %r10, %rcx          # rcx = &tmp[i][0]

    # A_row = A + i * nk * 8
    movq    %r14, %rdx
    imulq   %rax, %rdx
    shlq    $3, %rdx
    addq    %r11, %rdx          # rdx = &A[i][0]

    # j loop
    movq    $0, %rbx            # j = 0
.Lp1_j:
    cmpq    %r13, %rbx
    jge     .Lp1_next_i

    # acc = 0.0
    xorpd   %xmm0, %xmm0

    # k loop
    movq    $0, %r11            # k = 0 (using r11 as scratch, will restore A ptr later if needed, but we recompute)
.Lp1_k:
    cmpq    %r14, %r11
    jge     .Lp1_k_done

    # A[i][k] = A_row + k * 8
    movsd   (%rdx,%r11,8), %xmm1

    # B[k][j] = B + (k * nj + j) * 8
    # Address = r8 + (k * nj + j) * 8
    movq    %r13, %rdi
    imulq   %r11, %rdi
    addq    %rbx, %rdi
    shlq    $3, %rdi
    addq    %r8, %rdi
    movsd   (%rdi), %xmm2

    # acc += A[i][k] * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %r11
    jmp     .Lp1_k
.Lp1_k_done:

    # tmp[i][j] = alpha * acc
    mulsd   -40(%rbp), %xmm0

    # Store to tmp[i][j] = rcx + j * 8
    movsd   %xmm0, (%rcx,%rbx,8)

    addq    $1, %rbx
    jmp     .Lp1_j
.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i
.Lp1_done:

    # ============================================================
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # ============================================================
    movq    $0, %rax            # i = 0
.Lp2_i:
    cmpq    %r12, %rax
    jge     .Lp2_done

    # tmp_row = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    addq    %r10, %rcx          # rcx = &tmp[i][0]

    # D_row = D + i * nl * 8
    movq    -88(%rbp), %rdx     # D base
    movq    %r15, %r11
    imulq   %rax, %r11
    shlq    $3, %r11
    addq    %rdx, %r11          # r11 = &D[i][0]

    # j loop (over nl)
    movq    $0, %rbx            # j = 0
.Lp2_j:
    cmpq    %r15, %rbx
    jge     .Lp2_next_i

    # Load D[i][j] and scale by beta
    movsd   (%r11,%rbx,8), %xmm0
    mulsd   -48(%rbp), %xmm0    # xmm0 = beta * D[i][j]

    # acc = 0.0
    xorpd   %xmm1, %xmm1

    # k loop (over nj)
    movq    $0, %r14            # k = 0 (using r14 as scratch for k counter)
.Lp2_k:
    cmpq    %r13, %r14
    jge     .Lp2_k_done

    # tmp[i][k] = rcx + k * 8
    movsd   (%rcx,%r14,8), %xmm2

    # C[k][j] = C + (k * nl + j) * 8
    movq    %r15, %rdi
    imulq   %r14, %rdi
    addq    %rbx, %rdi
    shlq    $3, %rdi
    addq    %r9, %rdi
    movsd   (%rdi), %xmm3

    # acc += tmp[i][k] * C[k][j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    addq    $1, %r14
    jmp     .Lp2_k
.Lp2_k_done:

    # D[i][j] = beta*D[i][j] + acc
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rbx,8)

    addq    $1, %rbx
    jmp     .Lp2_j
.Lp2_next_i:
    addq    $1, %rax
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue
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
