.section .text
.balign 64
.globl mm2
.type mm2, @function
mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into registers
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack: [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
    movq    16(%rbp), %r10    # r10 = B
    movq    24(%rbp), %r11    # r11 = C
    movq    32(%rbp), %r12    # r12 = D

    movq    %rdi, %r13        # r13 = ni
    movq    %rsi, %r14        # r14 = nj
    movq    %rdx, %r15        # r15 = nk
    movq    %rcx, %rbp        # rbp = nl (temporarily)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    # Zero initialize tmp (ni x nj)
    movq    %r13, %rax            # ni
    imulq   %r14, %rax            # ni * nj
    testq   %rax, %rax
    jz      .L_phase1_k_loop
    leaq    (%r8), %rdi           # tmp pointer
    xorq    %rax, %rax
    vxorpd  %ymm2, %ymm2, %ymm2
    shrq    $2, %rax              # dummy, we use rcx for count
    movq    %r13, %rcx
    imulq   %r14, %rcx            # total elements
    shrq    $2, %rcx              # vector count
    testq   %rcx, %rcx
    jz      .L_zero_scalar
.L_zero_vec:
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_zero_vec
.L_zero_scalar:
    movq    %r13, %rcx
    imulq   %r14, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_phase1_k_loop
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_zero_scalar

    # ---------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # ---------------------------------------------------------
.L_phase1_k_loop:
    xorq    %rax, %rax            # i = 0
.L_outer_i:
    cmpq    %r13, %rax
    jge     .L_phase1_done

    xorq    %rcx, %rcx            # k = 0
.L_mid_k:
    cmpq    %r15, %rcx
    jge     .L_next_i

    # Load A[i][k]
    movq    %rax, %rdx
    imulq   %r15, %rdx            # i * nk
    addq    %rcx, %rdx            # i * nk + k
    leaq    (%r9,%rdx,8), %rdx    # &A[i][k]
    vmovsd  (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = A[i][k] * 4

    xorq    %rbx, %rbx            # j = 0
.L_inner_j_vec:
    # Vectorized loop: process 4 columns of B at a time
    leaq    0(,%r14,8), %rdx      # nj * 8 (row stride of B in bytes)
    imulq   %rcx, %rdx            # k * nj * 8
    leaq    (%r10,%rdx), %rdx     # &B[k][0]
    addq    %rbx, %rdx            # &B[k][j]

    # Check if we have 4 elements remaining
    movq    %r14, %rdi
    subq    %rbx, %rdi
    cmpq    $4, %rdi
    jl      .L_inner_j_scalar

    vmovupd (%rdx), %ymm3         # Load B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3   # A[i][k] * B[k][j..j+3]
    vmulpd  %ymm0, %ymm3, %ymm3   # alpha * ...

    # Accumulate into tmp[i][j..j+3]
    movq    %rax, %rsi
    imulq   %r14, %rsi            # i * nj
    addq    %rbx, %rsi            # i * nj + j
    leaq    (%r8,%rsi,8), %rsi    # &tmp[i][j]
    vaddpd  (%rsi), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)

    addq    $4, %rbx
    jmp     .L_inner_j_vec

.L_inner_j_scalar:
    # Scalar cleanup for remaining j
    cmpq    %r14, %rbx
    jge     .L_next_k
    movq    %rax, %rsi
    imulq   %r14, %rsi
    addq    %rbx, %rsi
    leaq    (%r8,%rsi,8), %rsi    # &tmp[i][j]
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    incq    %rbx
    jmp     .L_inner_j_scalar

.L_next_k:
    incq    %rcx
    jmp     .L_mid_k

.L_next_i:
    incq    %rax
    jmp     .L_outer_i

.L_phase1_done:

    # ---------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # ---------------------------------------------------------
    xorq    %rax, %rax            # i = 0
.L_outer_i2:
    cmpq    %r13, %rax
    jge     .L_phase2_done

    xorq    %rbx, %rbx            # j = 0
.L_mid_j:
    cmpq    %r14, %rbx
    jge     .L_next_i2

    # Load tmp[i][j]
    movq    %rax, %rdx
    imulq   %r14, %rdx            # i * nj
    addq    %rbx, %rdx            # i * nj + j
    leaq    (%r8,%rdx,8), %rdx    # &tmp[i][j]
    vmovsd  (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = tmp[i][j] * 4

    xorq    %rcx, %rcx            # l = 0
.L_inner_l_vec:
    leaq    0(,%rbp,8), %rdx      # nl * 8 (row stride of C)
    imulq   %rbx, %rdx            # j * nl * 8
    leaq    (%r11,%rdx), %rdx     # &C[j][0]
    addq    %rcx, %rdx            # &C[j][l]

    movq    %rbp, %rdi
    subq    %rcx, %rdi
    cmpq    $4, %rdi
    jl      .L_inner_l_scalar

    vmovupd (%rdx), %ymm3         # Load C[j][l..l+3]
    vmulpd  %ymm2, %ymm3, %ymm3   # tmp[i][j] * C[j][l..l+3]

    # Accumulate into D[i][l..l+3]
    movq    %rax, %rsi
    imulq   %rbp, %rsi            # i * nl
    addq    %rcx, %rsi            # i * nl + l
    leaq    (%r12,%rsi,8), %rsi   # &D[i][l]
    vaddpd  (%rsi), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)

    addq    $4, %rcx
    jmp     .L_inner_l_vec

.L_inner_l_scalar:
    cmpq    %rbp, %rcx
    jge     .L_next_j
    movq    %rax, %rsi
    imulq   %rbp, %rsi
    addq    %rcx, %rsi
    leaq    (%r12,%rsi,8), %rsi   # &D[i][l]
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    incq    %rcx
    jmp     .L_inner_l_scalar

.L_next_j:
    incq    %rbx
    jmp     .L_mid_j

.L_next_i2:
    incq    %rax
    jmp     .L_outer_i2

.L_phase2_done:
    # Apply beta scaling to D
    xorq    %rax, %rax            # i = 0
.L_scale_i:
    cmpq    %r13, %rax
    jge     .L_scale_done

    xorq    %rcx, %rcx            # l = 0
.L_scale_l_vec:
    movq    %rbp, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .L_scale_l_scalar

    movq    %rax, %rsi
    imulq   %rbp, %rsi
    addq    %rcx, %rsi
    leaq    (%r12,%rsi,8), %rsi   # &D[i][l]
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2   # beta * D[i][l..l+3]
    vmovupd %ymm2, (%rsi)

    addq    $4, %rcx
    jmp     .L_scale_l_vec

.L_scale_l_scalar:
    cmpq    %rbp, %rcx
    jge     .L_scale_next_i
    movq    %rax, %rsi
    imulq   %rbp, %rsi
    addq    %rcx, %rsi
    leaq    (%r12,%rsi,8), %rsi
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    incq    %rcx
    jmp     .L_scale_l_scalar

.L_scale_next_i:
    incq    %rax
    jmp     .L_scale_i

.L_scale_done:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
