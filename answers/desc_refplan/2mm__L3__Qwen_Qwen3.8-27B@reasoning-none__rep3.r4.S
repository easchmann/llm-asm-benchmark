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

    # Broadcast alpha and beta for vector use
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vshufpd   $0, %ymm0, %ymm0, %ymm0  # ymm0 = alpha broadcast (all 4 lanes)
    vinsertf128 $1, %xmm1, %ymm1, %ymm1
    vshufpd   $0, %ymm1, %ymm1, %ymm1  # ymm1 = beta broadcast (all 4 lanes)

    # ===== Phase 1: tmp = alpha * A * B =====
    movq    %r9, %r15         # r15 = A pointer (save A)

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
    vpxor   %xmm2, %xmm2, %xmm2
.Lzero_vec:
    movq    %r13, %rcx
    andq    $-32, %rcx
    cmpq    %rcx, %r13
    je      .Lzero_scalar
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vmovdqu %ymm2, (%r13)
    addq    $32, %r13
    cmpq    %r13, %rax
    jb      .Lzero_vec
.Lzero_scalar:
    cmpq    %r13, %rax
    je      .Lzero_done
    vmovsd  %xmm2, (%r13)
    addq    $8, %r13
    jmp     .Lzero_scalar
.Lzero_done:

    # k loop
    movq    $0, %rbp          # k = 0
.Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i

    # s = alpha * A[i][k]
    movsd   0(%r14, %rbp, 8), %xmm3   # A[i][k]
    vmulsd  %xmm0, %xmm3, %xmm3       # alpha * A[i][k]
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vshufpd   $0, %ymm3, %ymm3, %ymm3 # ymm3 = broadcast s

    # r15 = &B[k][0]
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
    vmulpd  %ymm3, %ymm4, %ymm4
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
    vmulsd  %xmm3, %xmm4, %xmm4
    movsd   (%r13), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm5
    movsd   %xmm5, (%r13)
    addq    $8, %r13
    addq    $8, %r15
    jmp     .Lp1_j_scalar
.Lp1_j_done:

    incq    %rbp
    jmp     .Lp1_k
.Lp1_next_i:
    incq    %rbx
    jmp     .Lp1_outer
.Lp1_done:

    # ===== Phase 2: D = beta * D + tmp * C =====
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
    movsd   0(%r13, %rbp, 8), %xmm3   # tmp[i][j]
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vshufpd   $0, %ymm3, %ymm3, %ymm3 # ymm3 = broadcast v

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
    vmulpd  %ymm3, %ymm4, %ymm4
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
    vmulsd  %xmm3, %xmm4, %xmm4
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
