    .text
    .globl mm2
    .type mm2, @function

# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   B, C, D on stack (offsets 16(%rsp), 24(%rsp), 32(%rsp) before push)

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Now: 56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D
    movq    56(%rsp), %r10      # r10 = B
    movq    64(%rsp), %r11      # r11 = C
    movq    72(%rsp), %r12      # r12 = D

    # Save alpha, beta
    movsd   %xmm0, -16(%rbp)    # save alpha at -16(%rbp)
    movsd   %xmm1, -24(%rbp)    # save beta at -24(%rbp)

    # Broadcast beta into ymm3 for phase 2
    vbroadcastsd %xmm1, %ymm3

    # Precompute strides
    movq    %rsi, %r13
    imulq   $8, %r13            # r13 = 8*nj (bytes per row for tmp/B)
    movq    %rdx, %r14
    imulq   $8, %r14            # r14 = 8*nk (bytes per row for A)
    movq    %rcx, %r15
    imulq   $8, %r15            # r15 = 8*nl (bytes per row for C/D)

    # Precompute vector iteration counts and tails
    movq    %rsi, %r10
    andq    $3, %r10            # r10 = nj % 4
    movq    %rsi, %r11
    andq    $-4, %r11
    shrq    $2, %r11            # r11 = nj/4 (vector iterations)
    movq    %rcx, %rax
    andq    $3, %rax            # rax = nl % 4
    movq    %rax, -32(%rbp)     # save nl%4
    movq    %rcx, %rax
    andq    $-4, %rax
    shrq    $2, %rax            # rax = nl/4
    movq    %rax, -40(%rbp)     # save nl/4

    # ---- Phase 1: tmp = alpha * A * B ----
    movq    $0, %rbx            # rbx = i

.Lp1_outer:
    cmpq    %rdi, %rbx
    jae     .Lp1_done

    # Compute row pointers
    movq    %rbx, %rax
    imulq   %rsi, %rax          # rax = i * nj
    leaq    (%r8, %rax, 8), %r13  # r13 = &tmp[i][0]

    # Clear tmp row (nj doubles)
    movq    %r11, %rax          # rax = nj/4
    testq   %rax, %rax
    je      .Lp1_clear_scalar

    movq    %r13, %rdi          # rdi = tmp row pointer
    vpxor   %ymm5, %ymm5

.Lp1_clear_vec:
    vmovups %ymm5, 0(%rdi)
    addq    $32, %rdi
    decq    %rax
    jne     .Lp1_clear_vec

.Lp1_clear_scalar:
    movq    %r10, %rax          # rax = nj % 4
    testq   %rax, %rax
    je      .Lp1_k_loop_start

.Lp1_clear_scalar_loop:
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    decq    %rax
    jne     .Lp1_clear_scalar_loop

.Lp1_k_loop_start:
    # Recompute r13 to start of row
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8, %rax, 8), %r13

    # k-loop
    movq    $0, %rbp            # rbp = k
    cmpq    %rdx, %rbp
    jae     .Lp1_next_row

.Lp1_k_loop:
    # s = alpha * A[i][k]
    movq    %rbx, %rax
    imulq   %rdx, %rax          # rax = i * nk
    addq    %rbp, %rax          # rax = i*nk + k
    vmovsd  0(%r9, %rax, 8), %xmm2
    vmulpd  %xmm0, %xmm2        # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2   # ymm2 = s broadcast

    # B row pointer: B + k*nj*8
    imulq   %r13, %rbp, %r15    # r15 = k * (8*nj)
    addq    %r10, %r15          # r15 = &B[k][0]

    # j-loop vector part
    movq    %r13, %rdi          # rdi = tmp row pointer
    movq    %r15, %rsi          # rsi = B row pointer
    movq    %r11, %rax          # rax = nj/4
    testq   %rax, %rax
    je      .Lp1_j_scalar

.Lp1_j_vec:
    vmulpd  %ymm2, 0(%rsi), %ymm5
    vaddpd  %ymm5, 0(%rdi), %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jne     .Lp1_j_vec

    # Scalar tail
    movq    %r10, %rax          # rax = nj % 4
    testq   %rax, %rax
    je      .Lp1_j_done

.Lp1_j_scalar:
    vmulpd  %xmm2, 0(%rsi), %xmm5
    vaddsd  0(%rdi), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lp1_j_scalar

.Lp1_j_done:
    incq    %rbp
    cmpq    %rdx, %rbp
    jl      .Lp1_k_loop

.Lp1_next_row:
    incq    %rbx
    jmp     .Lp1_outer

.Lp1_done:
    # ---- Phase 2: D = beta * D + tmp * C ----
    movq    $0, %rbx            # rbx = i

.Lp2_outer:
    cmpq    %rdi, %rbx
    jae     .Lp2_done

    # Row pointers
    movq    %rbx, %rax
    imulq   %rcx, %rax          # rax = i * nl
    leaq    (%r12, %rax, 8), %r14   # r14 = &D[i][0]
    movq    %rbx, %rax
    imulq   %rsi, %rax          # rax = i * nj
    leaq    (%r8, %rax, 8), %r13    # r13 = &tmp[i][0]

    # Scale D row by beta
    movq    -40(%rbp), %rax     # rax = nl/4
    testq   %rax, %rax
    je      .Lp2_scale_scalar

    movq    %r14, %rdi          # rdi = D row pointer

.Lp2_scale_vec:
    vmulpd  %ymm3, 0(%rdi), %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    decq    %rax
    jne     .Lp2_scale_vec

.Lp2_scale_scalar:
    movq    -32(%rbp), %rax     # rax = nl % 4
    testq   %rax, %rax
    je      .Lp2_j_loop_start

.Lp2_scale_scalar_loop:
    vmulpd  %xmm3, 0(%rdi), %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    decq    %rax
    jne     .Lp2_scale_scalar_loop

.Lp2_j_loop_start:
    # Restore r14 to start of D row
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %r14

    # j-loop
    movq    $0, %rbp            # rbp = j
    cmpq    %rsi, %rbp
    jae     .Lp2_next_row

.Lp2_j_loop:
    # Load tmp[i][j] and broadcast
    imulq   %rsi, %rbp, %rax    # rax = j * nj
    addq    %rbx, %rax          # rax = i*nj + j
    vmovsd  0(%r8, %rax, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = tmp[i][j] broadcast

    # C row pointer: C + j*nl*8
    imulq   %r15, %rbp, %r15    # r15 = j * (8*nl)
    addq    %r11, %r15          # r15 = &C[j][0]

    # l-loop vector part
    movq    %r14, %rdi          # rdi = D row pointer
    movq    %r15, %rsi          # rsi = C row pointer
    movq    -40(%rbp), %rax     # rax = nl/4
    testq   %rax, %rax
    je      .Lp2_l_scalar

.Lp2_l_vec:
    vmulpd  %ymm2, 0(%rsi), %ymm5
    vaddpd  %ymm5, 0(%rdi), %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jne     .Lp2_l_vec

    # Scalar tail
    movq    -32(%rbp), %rax     # rax = nl % 4
    testq   %rax, %rax
    je      .Lp2_l_done

.Lp2_l_scalar:
    vmulpd  %xmm2, 0(%rsi), %xmm5
    vaddsd  0(%rdi), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lp2_l_scalar

.Lp2_l_done:
    # Restore r14 to start of D row
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %r14

    incq    %rbp
    cmpq    %rsi, %rbp
    jl      .Lp2_j_loop

.Lp2_next_row:
    incq    %rbx
    jmp     .Lp2_outer

.Lp2_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
