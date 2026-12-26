    .text
    .globl  mm2
    .type   mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta, r8 = tmp, r9 = A
#   stack args: 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    16(%rbp), %rbx          # rbx = B
    movq    24(%rbp), %r12          # r12 = C
    movq    32(%rbp), %r13          # r13 = D
    movq    %rcx, -48(%rbp)         # save nl (rcx reused as loop counter)
    movq    %rsi, %rax
    andq    $-4, %rax
    movq    %rax, -56(%rbp)         # nj rounded down to a multiple of 4
    movq    %rcx, %rax
    andq    $-4, %rax
    movq    %rax, -64(%rbp)         # nl rounded down to a multiple of 4

    # ---------------- phase 1: tmp = alpha * A * B ----------------
    xorq    %r10, %r10              # i = 0
.Lp1_i:
    cmpq    %rdi, %r10
    jge     .Lp1_done
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r14      # r14 = &tmp[i][0]

    # tmp[i][0..nj) = 0
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %r11, %r11              # j = 0
.Lp1_zv:
    cmpq    -56(%rbp), %r11
    jge     .Lp1_zs
    vmovupd %ymm2, (%r14,%r11,8)
    addq    $4, %r11
    jmp     .Lp1_zv
.Lp1_zs:
    cmpq    %rsi, %r11
    jge     .Lp1_zdone
    movq    $0, (%r14,%r11,8)
    incq    %r11
    jmp     .Lp1_zs
.Lp1_zdone:

    movq    %r10, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %r15      # r15 = &A[i][0]

    xorq    %rcx, %rcx              # k = 0
.Lp1_k:
    cmpq    %rdx, %rcx
    jge     .Lp1_next_i
    movq    %rcx, %rax
    imulq   %rsi, %rax
    leaq    (%rbx,%rax,8), %rax     # rax = &B[k][0]
    vmovsd  (%r15,%rcx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3     # alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3
    xorq    %r11, %r11              # j = 0
.Lp1_jv:                            # tmp[i][j] += a * B[k][j], 4 at a time
    cmpq    -56(%rbp), %r11
    jge     .Lp1_js
    vmovupd (%rax,%r11,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%r14,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%r11,8)
    addq    $4, %r11
    jmp     .Lp1_jv
.Lp1_js:                            # scalar remainder
    cmpq    %rsi, %r11
    jge     .Lp1_next_k
    vmovsd  (%rax,%r11,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%r14,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r11,8)
    incq    %r11
    jmp     .Lp1_js
.Lp1_next_k:
    incq    %rcx
    jmp     .Lp1_k
.Lp1_next_i:
    incq    %r10
    jmp     .Lp1_i
.Lp1_done:

    # ---------------- phase 2: D = beta * D + tmp * C ----------------
    xorq    %r10, %r10              # i = 0
.Lp2_i:
    cmpq    %rdi, %r10
    jge     .Lp2_done
    movq    %r10, %rax
    imulq   -48(%rbp), %rax
    leaq    (%r13,%rax,8), %r14     # r14 = &D[i][0]
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r15      # r15 = &tmp[i][0]

    # D[i][0..nl) *= beta
    vbroadcastsd %xmm1, %ymm3
    xorq    %r11, %r11              # j = 0
.Lp2_bv:
    cmpq    -64(%rbp), %r11
    jge     .Lp2_bs
    vmovupd (%r14,%r11,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%r11,8)
    addq    $4, %r11
    jmp     .Lp2_bv
.Lp2_bs:
    cmpq    -48(%rbp), %r11
    jge     .Lp2_bdone
    vmovsd  (%r14,%r11,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r11,8)
    incq    %r11
    jmp     .Lp2_bs
.Lp2_bdone:

    xorq    %rcx, %rcx              # k = 0
.Lp2_k:
    cmpq    %rsi, %rcx
    jge     .Lp2_next_i
    movq    %rcx, %rax
    imulq   -48(%rbp), %rax
    leaq    (%r12,%rax,8), %rax     # rax = &C[k][0]
    vbroadcastsd (%r15,%rcx,8), %ymm3   # tmp[i][k]
    xorq    %r11, %r11              # j = 0
.Lp2_jv:                            # D[i][j] += t * C[k][j], 4 at a time
    cmpq    -64(%rbp), %r11
    jge     .Lp2_js
    vmovupd (%rax,%r11,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%r14,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%r11,8)
    addq    $4, %r11
    jmp     .Lp2_jv
.Lp2_js:                            # scalar remainder
    cmpq    -48(%rbp), %r11
    jge     .Lp2_next_k
    vmovsd  (%rax,%r11,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%r14,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r11,8)
    incq    %r11
    jmp     .Lp2_js
.Lp2_next_k:
    incq    %rcx
    jmp     .Lp2_k
.Lp2_next_i:
    incq    %r10
    jmp     .Lp2_i
.Lp2_done:

    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
