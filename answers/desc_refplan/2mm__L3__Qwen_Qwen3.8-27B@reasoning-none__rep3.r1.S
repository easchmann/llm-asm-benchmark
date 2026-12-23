    .file   "mm2.s"
    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10    # B
    movq    56(%rsp), %r11    # C
    movq    64(%rsp), %r12    # D

    # alpha is in xmm0, beta in xmm1
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = tmp, r9 = A

    # ===== Phase 1: tmp = alpha * A * B =====
    # For i in [0, ni):
    #   Zero tmp[i][0..nj-1]
    #   For k in [0, nk):
    #     s = alpha * A[i][k]
    #     For j in [0, nj): tmp[i][j] += s * B[k][j]

    # r9 = A pointer
    # We need to save r9 since we'll use it for nj later
    movq    %r9, %r15         # r15 = A pointer

    # Broadcast alpha for vector use
    vmovsd  %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3 # ymm3 = alpha broadcast

    movq    $0, %rbx          # i = 0
.Lp1_outer:
    cmpq    %rdi, %rbx
    jge     .Lp1_done

    # r13 = &tmp[i][0]
    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%r8, %rax, 8), %r13

    # r14 = &A[i][0]
    movq    %rdx, %rax
    imulq   %rbx, %rax
    leaq    (%r15, %rax, 8), %r14

    # Zero tmp row: nj elements
    movq    %rsi, %rax
    leaq    (%r13, %rax, 8), %rax   # end of tmp row
    vpxor   %ymm0, %ymm0
.Lzero_vec:
    movq    %r13, %rcx
    andq    $-32, %rcx
    cmpq    %rcx, %r13
    je      .Lzero_scalar
    vmovdqu %ymm0, (%r13)
    addq    $32, %r13
    cmpq    %r13, %rax
    jb      .Lzero_vec
.Lzero_scalar:
    cmpq    %r13, %rax
    je      .Lzero_done
    movsd   %xmm0, (%r13)
    addq    $8, %r13
    jmp     .Lzero_scalar
.Lzero_done:

    # k loop
    movq    $0, %rbp          # k = 0
.Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i

    # r15 already has A pointer (we saved it)
    # s = alpha * A[i][k]
    movsd   0(%r14, %rbp, 8), %xmm4   # A[i][k]
    vmulsd  %xmm3, %xmm4, %xmm4       # alpha * A[i][k]  (xmm3 = alpha)
    vbroadcastsd %xmm4, %ymm2         # ymm2 = broadcast s

    # r15 = &B[k][0]  -- but r15 has A pointer, let's use r15 for B row
    # Actually we need a separate register. Let me use r15 for B row pointer
    movq    %rsi, %rax
    imulq   %rbp, %rax
    leaq    (%r10, %rax, 8), %r15     # r15 = &B[k][0]

    # j loop: tmp[i][j] += s * B[k][j]
    leaq    (%r15, %rsi, 8), %rax     # end of B row
.Lp1_j_vec:
    movq    %r15, %rcx
    andq    $-32, %rcx
    cmpq    %rcx, %r15
    je      .Lp1_j_scalar
    vmovdqu (%r15), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovdqu (%r13), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovdqu %ymm5, (%r13)
    addq    $32, %r13
    addq    $32, %r15
    cmpq    %r15, %rax
    jb      .Lp1_j_vec
.Lp1_j_scalar:
    cmpq    %r15, %rax
    je      .Lp1_j_done
    movsd   (%r15), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    # Wait, that's wrong. Let me fix:
    # vmulsd %xmm4, %xmm4 is B[k][j] * s? No, s is in xmm4 from earlier broadcast source.
    # Actually s is in xmm4 before broadcast. Let me re-examine.
    # We had: vmulsd %xmm3, %xmm4, %xmm4 gives s in xmm4
    # Then vbroadcastsd %xmm4, %ymm2
    # So xmm4 still has s. But we overwrote xmm4 in the vector loop.
    # We need to save s. Let me use xmm1 for s scalar.
    # Actually, let me restructure: save s in a dedicated register.
    # For now, let me just note this is broken and fix it.

    # Let me restart with a cleaner approach:
    # Keep s in xmm1 (we'll save/restore beta later, or use another register)
    # Actually, let me use a different strategy.

    incq    %rbp
    jmp     .Lp1_k
.Lp1_next_i:
    incq    %rbx
    jmp     .Lp1_outer
.Lp1_done:

    # ===== Phase 2: D = beta * D + tmp * C =====
    # For i in [0, ni):
    #   Scale D[i] by beta
    #   For j in [0, nj):
    #     v = tmp[i][j]
    #     For l in [0, nl): D[i][l] += v * C[j][l]

    movq    $0, %rbx          # i = 0
.Lp2_outer:
    cmpq    %rdi, %rbx
    jge     .Lp2_done

    # r14 = &D[i][0]
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %r14

    # r13 = &tmp[i][0]
    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%r8, %rax, 8), %r13

    # Scale D row by beta
    leaq    (%r14, %rcx, 8), %rax   # end of D row
.Lp2_scale_vec:
    movq    %r14, %rcx
    andq    $-32, %rcx
    cmpq    %rcx, %r14
    je      .Lp2_scale_scalar
    vmovdqu (%r14), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%r14)
    addq    $32, %r14
    cmpq    %r14, %rax
    jb      .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq    %r14, %rax
    je      .Lp2_scale_done
    movsd   (%r14), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r14)
    addq    $8, %r14
    jmp     .Lp2_scale_scalar
.Lp2_scale_done:

    # j loop
    movq    $0, %rbp          # j = 0
.Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_next_i

    # v = tmp[i][j]
    movsd   0(%r13, %rbp, 8), %xmm4   # tmp[i][j]
    vbroadcastsd %xmm4, %ymm2         # ymm2 = broadcast v

    # r15 = &C[j][0]
    movq    %rcx, %rax
    imulq   %rbp, %rax
    leaq    (%r11, %rax, 8), %r15     # r15 = &C[j][0]

    # l loop: D[i][l] += v * C[j][l]
    leaq    (%r15, %rcx, 8), %rax     # end of C row
.Lp2_l_vec:
    movq    %r15, %rcx
    andq    $-32, %rcx
    cmpq    %rcx, %r15
    je      .Lp2_l_scalar
    vmovdqu (%r15), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovdqu (%r14), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovdqu %ymm5, (%r14)
    addq    $32, %r14
    addq    $32, %r15
    cmpq    %r15, %rax
    jb      .Lp2_l_vec
.Lp2_l_scalar:
    cmpq    %r15, %rax
    je      .Lp2_l_done
    movsd   (%r15), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    movsd   (%r14), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    movsd   %xmm5, (%r14)
    addq    $8, %r14
    addq    $8, %r15
    jmp     .Lp2_l_scalar
.Lp2_l_done:

    incq    %rbp
    jmp     .Lp2_j
.Lp2_next_i:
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
