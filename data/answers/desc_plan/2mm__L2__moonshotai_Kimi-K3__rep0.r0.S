# mm2:  D = alpha * A * B * C + beta * D
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64 argument locations:
#   rdi = ni        rsi = nj        rdx = nk        rcx = nl
#   r8  = tmp       r9  = A
#   [rbp+16] = B    [rbp+24] = C    [rbp+32] = D
#   xmm0 = alpha    xmm1 = beta
#
# Register use:
#   r12 = i          r13 = k          r14 = j           rax = scratch
#   ymm4 = broadcast alpha (phase 1) / broadcast beta (phase 2)
#   ymm5 = four 0.0 lanes             xmm6 = saved scalar beta
#   ymm3 = broadcast per-k scalar     ymm1/xmm1 = scratch
# Phase 1: rdx = nk, r9 = A base,  r10 = B base,
#          r15 = &A[i][0], rbx = &tmp[i][0], r11 = &B[k][0]
# Phase 2: rsi = nj as k-bound, rcx = nl, r10 = C base, r11 = D base,
#          r9  = &tmp[i][0], r15 = &D[i][0], rdx = &C[k][0]

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm4        # ymm4 = alpha in all 4 lanes (AVX2)
    vxorpd  %ymm5, %ymm5, %ymm5      # ymm5 = 0.0
    vmovapd %xmm1, %xmm6             # xmm6 = beta (kept safe all of phase 1)

# ================= Phase 1: tmp = alpha * A * B =================

    movq    16(%rbp), %r10           # r10 = B base

    xorq    %r12, %r12               # i = 0
.Lp1_i_loop:
    cmpq    %rdi, %r12               # i >= ni ?
    jge     .Lp1_done

    movq    %r12, %rax
    imulq   %rdx, %rax               # i * nk
    leaq    (%r9,%rax,8), %r15       # r15 = &A[i][0]
    movq    %r12, %rax
    imulq   %rsi, %rax               # i * nj
    leaq    (%r8,%rax,8), %rbx       # rbx = &tmp[i][0]

    # --- zero tmp row i ---
    xorq    %r14, %r14               # j = 0
.Lp1_zv:                               # vector part: while j+4 <= nj
    leaq    4(%r14), %rax
    cmpq    %rsi, %rax
    jg      .Lp1_zs
    vmovupd %ymm5, (%rbx,%r14,8)
    addq    $4, %r14
    jmp     .Lp1_zv
.Lp1_zs:                               # scalar part: while j < nj
    cmpq    %rsi, %r14
    jge     .Lp1_zdone
    vmovsd  %xmm5, (%rbx,%r14,8)
    incq    %r14
    jmp     .Lp1_zs
.Lp1_zdone:

    # --- for k = 0 .. nk-1: tmp[i][:] += (alpha*A[i][k]) * B[k][:] ---
    xorq    %r13, %r13               # k = 0
.Lp1_k_loop:
    cmpq    %rdx, %r13               # k >= nk ?
    jge     .Lp1_k_done

    movq    %r13, %rax
    imulq   %rsi, %rax               # k * nj
    leaq    (%r10,%rax,8), %r11      # r11 = &B[k][0]

    vbroadcastsd (%r15,%r13,8), %ymm3   # ymm3 = A[i][k] x4
    vmulpd  %ymm4, %ymm3, %ymm3      # ymm3 = alpha*A[i][k] x4

    xorq    %r14, %r14               # j = 0
.Lp1_mv:                               # vector part: while j+4 <= nj
    leaq    4(%r14), %rax
    cmpq    %rsi, %rax
    jg      .Lp1_ms
    vmovupd (%r11,%r14,8), %ymm1     # B[k][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rbx,%r14,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%r14,8)     # tmp[i][j..j+3] += ...
    addq    $4, %r14
    jmp     .Lp1_mv
.Lp1_ms:                               # scalar part: while j < nj
    cmpq    %rsi, %r14
    jge     .Lp1_mdone
    vmovsd  (%r11,%r14,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rbx,%r14,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%r14,8)
    incq    %r14
    jmp     .Lp1_ms
.Lp1_mdone:
    incq    %r13
    jmp     .Lp1_k_loop
.Lp1_k_done:
    incq    %r12
    jmp     .Lp1_i_loop
.Lp1_done:

# ============ Phase 2: D = beta * D + tmp * C ============

    movq    24(%rbp), %r10           # r10 = C base
    movq    32(%rbp), %r11           # r11 = D base
    vbroadcastsd %xmm6, %ymm4        # ymm4 = beta in all 4 lanes

    xorq    %r12, %r12               # i = 0
.Lp2_i_loop:
    cmpq    %rdi, %r12               # i >= ni ?
    jge     .Lp2_done

    movq    %r12, %rax
    imulq   %rsi, %rax               # i * nj
    leaq    (%r8,%rax,8), %r9        # r9 = &tmp[i][0]
    movq    %r12, %rax
    imulq   %rcx, %rax               # i * nl
    leaq    (%r11,%rax,8), %r15      # r15 = &D[i][0]

    # --- scale D row i by beta ---
    xorq    %r14, %r14               # j = 0
.Lp2_sv:                               # vector part: while j+4 <= nl
    leaq    4(%r14), %rax
    cmpq    %rcx, %rax
    jg      .Lp2_ss
    vmovupd (%r15,%r14,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .Lp2_sv
.Lp2_ss:                               # scalar part: while j < nl
    cmpq    %rcx, %r14
    jge     .Lp2_sdone
    vmovsd  (%r15,%r14,8), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r14,8)
    incq    %r14
    jmp     .Lp2_ss
.Lp2_sdone:

    # --- for k = 0 .. nj-1: D[i][:] += tmp[i][k] * C[k][:] ---
    xorq    %r13, %r13               # k = 0
.Lp2_k_loop:
    cmpq    %rsi, %r13               # k >= nj ?
    jge     .Lp2_k_done

    movq    %r13, %rax
    imulq   %rcx, %rax               # k * nl
    leaq    (%r10,%rax,8), %rdx      # rdx = &C[k][0]

    vbroadcastsd (%r9,%r13,8), %ymm3 # ymm3 = tmp[i][k] x4

    xorq    %r14, %r14               # j = 0
.Lp2_mv:                               # vector part: while j+4 <= nl
    leaq    4(%r14), %rax
    cmpq    %rcx, %rax
    jg      .Lp2_ms
    vmovupd (%rdx,%r14,8), %ymm1     # C[k][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r15,%r14,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%r14,8)     # D[i][j..j+3] += ...
    addq    $4, %r14
    jmp     .Lp2_mv
.Lp2_ms:                               # scalar part: while j < nl
    cmpq    %rcx, %r14
    jge     .Lp2_mdone
    vmovsd  (%rdx,%r14,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r15,%r14,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r14,8)
    incq    %r14
    jmp     .Lp2_ms
.Lp2_mdone:
    incq    %r13
    jmp     .Lp2_k_loop
.Lp2_k_done:
    incq    %r12
    jmp     .Lp2_i_loop
.Lp2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
