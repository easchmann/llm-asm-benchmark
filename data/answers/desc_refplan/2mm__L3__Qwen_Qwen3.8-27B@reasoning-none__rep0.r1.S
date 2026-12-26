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

    # Entry (System V):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl
    #   r8 = tmp, r9 = A
    #   stack (before pushes): B, C, D
    #   xmm0 = alpha, xmm1 = beta

    # After 8 pushes, rsp decreased by 64.
    # Original stack args were at rsp+0 (B), rsp+8 (C), rsp+16 (D) before pushes.
    # After 8 pushes, those are at 64(%rsp), 72(%rsp), 80(%rsp).
    movq    64(%rsp), %r10    # B
    movq    72(%rsp), %r11    # C
    movq    80(%rsp), %r12    # D

    # Broadcast alpha and beta
    vmovsd  %xmm0, %ymm2      # ymm2 = alpha
    vmovsd  %xmm1, %ymm3      # ymm3 = beta

    # ---- Phase 1: tmp = alpha * A * B ----
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, tmp is ni x nj

    movq    %rdi, %rbx        # rbx = i
    testq   %rdi, %rdi
    jle     .Lphase1_end

.Lp1_i_loop:
    # Compute &tmp[i][0]
    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    leaq    (%r8,%rax,8), %r13   # r13 = &tmp[i][0]

    # Zero out row i of tmp (nj elements)
    movq    %rsi, %rax        # rax = nj
    testq   %rax, %rax
    jle     .Lp1_zero_done
    leaq    (%r13), %rcx      # rcx = pointer
    leaq    (%r13,%rax,8), %r14  # r14 = end
.Lp1_zero_loop:
    cmpq    %r14, %rcx
    jae     .Lp1_zero_done
    movsd   $0.0, (%rcx)
    addq    $8, %rcx
    jmp     .Lp1_zero_loop
.Lp1_zero_done:

    # Compute &A[i][0]
    movq    %rbx, %rax
    imulq   %rdx, %rax        # rax = i * nk
    leaq    (%r9,%rax,8), %r14   # r14 = &A[i][0]

    # k loop
    movq    $0, %rbp          # rbp = k
.Lp1_k_loop:
    cmpq    %rdx, %rbp
    jge     .Lp1_k_done

    # s = alpha * A[i][k]
    movsd   (%r14,%rbp,8), %ymm4
    vmulsd  %ymm2, %ymm4, %ymm4  # ymm4 = alpha * A[i][k]

    # Compute &B[k][0]
    movq    %rbp, %rax
    imulq   %rsi, %rax        # rax = k * nj
    leaq    (%r10,%rax,8), %r15   # r15 = &B[k][0]

    # j loop
    movq    $0, %r12          # r12 = j
.Lp1_j_loop:
    cmpq    %rsi, %r12
    jge     .Lp1_j_done

    # tmp[i][j] += s * B[k][j]
    movsd   (%r15,%r12,8), %ymm5
    vmulsd  %ymm4, %ymm5, %ymm5
    addsd   %ymm5, (%r13,%r12,8)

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
    # tmp is ni x nj, C is nj x nl, D is ni x nl

    movq    $0, %rbx          # rbx = i
    testq   %rdi, %rdi
    jle     .Lphase2_end

.Lp2_i_loop:
    # Compute &D[i][0]
    movq    %rbx, %rax
    imulq   %rcx, %rax        # rax = i * nl
    leaq    (%r12,%rax,8), %r13   # r13 = &D[i][0]

    # Scale row i of D by beta
    movq    %rcx, %rax        # rax = nl
    testq   %rax, %rax
    jle     .Lp2_scale_done
    leaq    (%r13), %rcx      # rcx = pointer
    leaq    (%r13,%rax,8), %r14  # r14 = end
.Lp2_scale_loop:
    cmpq    %r14, %rcx
    jae     .Lp2_scale_done
    vmulsd  %ymm3, (%rcx), (%rcx)
    addq    $8, %rcx
    jmp     .Lp2_scale_loop
.Lp2_scale_done:

    # Compute &tmp[i][0]
    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    leaq    (%r8,%rax,8), %r14   # r14 = &tmp[i][0]

    # j loop
    movq    $0, %rbp          # rbp = j
.Lp2_j_loop:
    cmpq    %rsi, %rbp
    jge     .Lp2_j_done

    # t = tmp[i][j]
    movsd   (%r14,%rbp,8), %ymm2

    # Compute &C[j][0]
    movq    %rbp, %rax
    imulq   %rcx, %rax        # rax = j * nl
    leaq    (%r11,%rax,8), %r15   # r15 = &C[j][0]

    # l loop
    movq    $0, %rax          # rax = l
.Lp2_l_loop:
    cmpq    %rcx, %rax
    jge     .Lp2_l_done

    # D[i][l] += t * C[j][l]
    movsd   (%r15,%rax,8), %ymm5
    vmulsd  %ymm2, %ymm5, %ymm5
    addsd   %ymm5, (%r13,%rax,8)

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
