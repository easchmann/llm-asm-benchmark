    .text
    .globl mm2
    .type mm2, @function

# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   B at 8(%rsp), C at 16(%rsp), D at 24(%rsp)

mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # After 8 pushes (64 bytes), original rsp is at 64(%rsp)
    # B was at rsp0+8, now at rsp+64+8 = rsp+72
    # C was at rsp0+16, now at rsp+64+16 = rsp+80
    # D was at rsp0+24, now at rsp+64+24 = rsp+88

    movq    72(%rsp), %r10      # r10 = B
    movq    80(%rsp), %r11      # r11 = C
    movq    88(%rsp), %r12      # r12 = D

    # Save alpha and beta
    subq    $16, %rsp           # allocate 16 bytes for alpha and beta
    movsd   %xmm0, 0(%rsp)     # alpha at 0(%rsp)
    movsd   %xmm1, 8(%rsp)     # beta at 8(%rsp)

    # Broadcast beta into ymm3
    vmovsd  8(%rsp), %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = beta broadcast

    # Precompute row strides (bytes per row)
    movq    %rsi, %rax
    imulq   $8, %rax
    movq    %rax, -24(%rsp)    # 8*nj (bytes per row for tmp/B)

    movq    %rdx, %rax
    imulq   $8, %rax
    movq    %rax, -32(%rsp)    # 8*nk (bytes per row for A)

    movq    %rcx, %rax
    imulq   $8, %rax
    movq    %rax, -40(%rsp)    # 8*nl (bytes per row for C/D)

    # ---- Phase 1: tmp = alpha * A * B ----
    movq    $0, %rbx            # rbx = i

.Lp1_outer:
    cmpq    %rdi, %rbx
    jae     .Lp1_done

    # Compute row pointer for tmp[i]
    movq    %rbx, %rax
    imulq   %rsi, %rax          # rax = i * nj
    leaq    (%r8, %rax, 8), %r13  # r13 = &tmp[i][0]

    # Clear tmp row (nj doubles)
    movq    %rsi, %rax
    andq    $-4, %rax
    shrq    $2, %rax            # rax = nj/4
    testq   %rax, %rax
    je      .Lp1_clear_scalar

    movq    %r13, %rdi          # rdi = tmp row pointer
    vpxor   %ymm5, %ymm5, %ymm5  # ymm5 = 0

.Lp1_clear_vec:
    vmovups %ymm5, 0(%rdi)
    addq    $32, %rdi
    decq    %rax
    jne     .Lp1_clear_vec

.Lp1_clear_scalar:
    movq    %rsi, %rax
    andq    $3, %rax            # rax = nj % 4
    testq   %rax, %rax
    je      .Lp1_k_loop_start

    # rdi is already at the end of the vector part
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
    vmulpd  0(%rsp), %xmm2, %xmm2    # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2   # ymm2 = s broadcast

    # B row pointer: B + k*nj*8
    movq    -24(%rsp), %rax     # rax = 8*nj
    imulq   %rbp, %rax          # rax = k * (8*nj)
    addq    %r10, %rax          # rax = &B[k][0]
    movq    %rax, %rsi          # rsi = B row pointer

    # j-loop vector part
    movq    %r13, %rdi          # rdi = tmp row pointer (start)
    movq    %rsi, %rax
    andq    $-4, %rax
    shrq    $2, %rax            # rax = nj/4
    testq   %rax, %rax
    je      .Lp1_j_scalar

.Lp1_j_vec:
    vmulpd  0(%rsi), %ymm2, %ymm5
    vaddpd  0(%rdi), %ymm5, %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jne     .Lp1_j_vec

    # Scalar tail
.Lp1_j_scalar:
    movq    %rsi, %rax
    andq    $3, %rax            # rax = nj % 4
    testq   %rax, %rax
    je      .Lp1_j_done

.Lp1_j_scalar_loop:
    vmulpd  0(%rsi), %xmm2, %xmm5
    vaddsd  0(%rdi), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lp1_j_scalar_loop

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
    movq    %rcx, %rax
    andq    $-4, %rax
    shrq    $2, %rax            # rax = nl/4
    testq   %rax, %rax
    je      .Lp2_scale_scalar

    movq    %r14, %rdi          # rdi = D row pointer

.Lp2_scale_vec:
    vmulpd  0(%rdi), %ymm3, %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    decq    %rax
    jne     .Lp2_scale_vec

.Lp2_scale_scalar:
    movq    %rcx, %rax
    andq    $3, %rax            # rax = nl % 4
    testq   %rax, %rax
    je      .Lp2_j_loop_start

.Lp2_scale_scalar_loop:
    vmulpd  0(%rdi), %xmm3, %xmm5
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
    movq    -40(%rsp), %rax     # rax = 8*nl
    imulq   %rbp, %rax          # rax = j * (8*nl)
    addq    %r11, %rax          # rax = &C[j][0]
    movq    %rax, %rsi          # rsi = C row pointer

    # l-loop vector part
    movq    %r14, %rdi          # rdi = D row pointer
    movq    %rcx, %rax
    andq    $-4, %rax
    shrq    $2, %rax            # rax = nl/4
    testq   %rax, %rax
    je      .Lp2_l_scalar

.Lp2_l_vec:
    vmulpd  0(%rsi), %ymm2, %ymm5
    vaddpd  0(%rdi), %ymm5, %ymm5
    vmovupd %ymm5, 0(%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jne     .Lp2_l_vec

    # Scalar tail
.Lp2_l_scalar:
    movq    %rcx, %rax
    andq    $3, %rax            # rax = nl % 4
    testq   %rax, %rax
    je      .Lp2_l_done

.Lp2_l_scalar_loop:
    vmulpd  0(%rsi), %xmm2, %ymm5
    vaddsd  0(%rdi), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lp2_l_scalar_loop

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
    addq    $16, %rsp           # undo subq
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
