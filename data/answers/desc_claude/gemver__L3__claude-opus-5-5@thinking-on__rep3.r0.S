    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: w, x, y, z
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10          # w
    movq    56(%rsp), %r11          # x
    movq    64(%rsp), %r14          # y
    movq    72(%rsp), %r15          # z

    vbroadcastsd %xmm1, %ymm1       # beta in all lanes (low lane = scalar beta)

    movq    %rdi, %rax
    andq    $-4, %rax               # n rounded down to multiple of 4

    # ---------------- Pass 1: update A, accumulate x += beta*A^T*y ----------
    movq    %rsi, %rbx              # row pointer
    xorl    %r12d, %r12d            # i
.Lrow1:
    vbroadcastsd (%rdx,%r12,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r12,8),  %ymm3   # u2[i]
    vbroadcastsd (%r14,%r12,8), %ymm5   # y[i]
    xorl    %r13d, %r13d            # j
    testq   %rax, %rax
    jz      .Lt1
.Lv1:
    vmulpd  (%rcx,%r13,8), %ymm2, %ymm6     # u1[i]*v1[j]
    vaddpd  (%rbx,%r13,8), %ymm6, %ymm6     # A + u1*v1
    vmulpd  (%r9,%r13,8), %ymm3, %ymm7      # u2[i]*v2[j]
    vaddpd  %ymm7, %ymm6, %ymm6             # + u2*v2
    vmovupd %ymm6, (%rbx,%r13,8)
    vmulpd  %ymm1, %ymm6, %ymm6             # beta*A
    vmulpd  %ymm5, %ymm6, %ymm6             # *y[i]
    vaddpd  (%r11,%r13,8), %ymm6, %ymm6     # x[j] + ...
    vmovupd %ymm6, (%r11,%r13,8)
    addq    $4, %r13
    cmpq    %rax, %r13
    jb      .Lv1
.Lt1:
    cmpq    %rdi, %r13
    jae     .Lend1
    vmulsd  (%rcx,%r13,8), %xmm2, %xmm6
    vaddsd  (%rbx,%r13,8), %xmm6, %xmm6
    vmulsd  (%r9,%r13,8), %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rbx,%r13,8)
    vmulsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  (%r11,%r13,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%r13,8)
    incq    %r13
    jmp     .Lt1
.Lend1:
    leaq    (%rbx,%rdi,8), %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lrow1

    # ---------------- Pass 2: x += z ----------------
    xorl    %r13d, %r13d
    testq   %rax, %rax
    jz      .Lt2
.Lv2:
    vmovupd (%r11,%r13,8), %ymm6
    vaddpd  (%r15,%r13,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%r13,8)
    addq    $4, %r13
    cmpq    %rax, %r13
    jb      .Lv2
.Lt2:
    cmpq    %rdi, %r13
    jae     .Lend2
    vmovsd  (%r11,%r13,8), %xmm6
    vaddsd  (%r15,%r13,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%r13,8)
    incq    %r13
    jmp     .Lt2
.Lend2:

    # ---------------- Pass 3: w += alpha * A * x ----------------
    movq    %rsi, %rbx
    xorl    %r12d, %r12d
.Lrow3:
    vxorpd  %ymm6, %ymm6, %ymm6
    xorl    %r13d, %r13d
    testq   %rax, %rax
    jz      .Lh3
.Lv3:
    vmovupd (%rbx,%r13,8), %ymm7
    vmulpd  (%r11,%r13,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    addq    $4, %r13
    cmpq    %rax, %r13
    jb      .Lv3
.Lh3:
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
.Lt3:
    cmpq    %rdi, %r13
    jae     .Lend3
    vmovsd  (%rbx,%r13,8), %xmm7
    vmulsd  (%r11,%r13,8), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    incq    %r13
    jmp     .Lt3
.Lend3:
    vmulsd  %xmm0, %xmm6, %xmm6         # alpha * sum
    vaddsd  (%r10,%r12,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r12,8)
    leaq    (%rbx,%rdi,8), %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lrow3

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
