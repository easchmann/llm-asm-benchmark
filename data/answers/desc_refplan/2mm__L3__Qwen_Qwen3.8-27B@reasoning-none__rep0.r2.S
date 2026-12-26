    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # After 8 pushes (64 bytes), stack args are at:
    #   64(%rsp) = B, 72(%rsp) = C, 80(%rsp) = D
    movq    64(%rsp), %r10    # B
    movq    72(%rsp), %r11    # C
    movq    80(%rsp), %r12    # D

    # Broadcast alpha and beta
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = alpha broadcast
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = beta broadcast

    # ---- Phase 1: tmp = alpha * A * B ----
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]

    testq   %rdi, %rdi        # ni == 0?
    jle     .Lphase1_end

    movq    $0, %rbx          # rbx = i
.Lp1_i_loop:
    # r13 = &tmp[i][0]
    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    leaq    (%r8,%rax,8), %r13   # r13 = &tmp[i][0]

    # Zero out row i of tmp
    movq    %rsi, %rax        # rax = nj
    movq    %r13, %rcx        # rcx = pointer to tmp[i][0]
.Lp1_zero_loop:
    testq   %rax, %rax
    jle     .Lp1_zero_done
    movsd   (%rcx), %xmm6     # load 0.0 placeholder won't work; use xor instead
    xorpd   %xmm6, %xmm6
    movsd   %xmm6, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jmp     .Lp1_zero_loop
.Lp1_zero_done:

    # r14 = &A[i][0]
    movq    %rbx, %rax
    imulq   %rdx, %rax        # rax = i * nk
    leaq    (%r9,%rax,8), %r14   # r14 = &A[i][0]

    # k loop
    movq    $0, %rbp          # rbp = k
.Lp1_k_loop:
    cmpq    %rdx, %rbp
    jge     .Lp1_k_done

    # s = alpha * A[i][k]
    movsd   (%r14,%rbp,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4  # xmm4 = alpha * A[i][k]

    # r15 = &B[k][0]
    movq    %rbp, %rax
    imulq   %rsi, %rax        # rax = k * nj
    leaq    (%r10,%rax,8), %r15   # r15 = &B[k][0]

    # j loop
    movq    $0, %r12          # r12 = j
.Lp1_j_loop:
    cmpq    %rsi, %r12
    jge     .Lp1_j_done

    # tmp[i][j] += s * B[k][j]
    movsd   (%r15,%r12,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovupd %xmm5, %ymm7      # move to ymm7? No, let's use scalar addsd
    # Actually, let's just use scalar ops for correctness
    addsd   (%r13,%r12,8), %xmm5
    movsd   %xmm5, (%r13,%r12,8)

    addq    $1, %r12
    jmp     .Lp1_j_loop
.Lp1_j_done:

    addq    $1, %rbp
    jmp     .Lp1_k_loop
.Lp1_k_done:

    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lp1_i_loop
.Lphase1_end:

    # ---- Phase 2: D = beta * D + tmp * C ----
    # D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]

    testq   %rdi, %rdi
    jle     .Lphase2_end

    movq    $0, %rbx          # rbx = i
.Lp2_i_loop:
    # r13 = &D[i][0]
    movq    %rbx, %rax
    imulq   %rcx, %rax        # rax = i * nl
    leaq    (%r12,%rax,8), %r13   # r13 = &D[i][0]

    # Scale row i of D by beta
    movq    %rcx, %rax        # rax = nl
    movq    %r13, %rcx        # rcx = pointer to D[i][0]
.Lp2_scale_loop:
    testq   %rax, %rax
    jle     .Lp2_scale_done
    vmulsd  %xmm1, (%rcx), %xmm6
    movsd   %xmm6, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jmp     .Lp2_scale_loop
.Lp2_scale_done:

    # r14 = &tmp[i][0]
    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    leaq    (%r8,%rax,8), %r14   # r14 = &tmp[i][0]

    # j loop
    movq    $0, %rbp          # rbp = j
.Lp2_j_loop:
    cmpq    %rsi, %rbp
    jge     .Lp2_j_done

    # t = tmp[i][j]
    movsd   (%r14,%rbp,8), %xmm2

    # r15 = &C[j][0]
    movq    %rbp, %rax
    imulq   %rcx, %rax        # rax = j * nl
    leaq    (%r11,%rax,8), %r15   # r15 = &C[j][0]

    # l loop
    movq    $0, %rax          # rax = l
.Lp2_l_loop:
    cmpq    %rcx, %rax
    jge     .Lp2_l_done

    # D[i][l] += t * C[j][l]
    movsd   (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    addsd   (%r13,%rax,8), %xmm5
    movsd   %xmm5, (%r13,%rax,8)

    addq    $1, %rax
    jmp     .Lp2_l_loop
.Lp2_l_done:

    addq    $1, %rbp
    jmp     .Lp2_j_loop
.Lp2_j_done:

    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lp2_i_loop
.Lphase2_end:

    vzeroupper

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
