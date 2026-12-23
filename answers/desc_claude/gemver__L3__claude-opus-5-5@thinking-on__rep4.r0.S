    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: 8(%rsp)=w, 16=x, 24=y, 32=z
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    # after 4 pushes: w=40, x=48, y=56, z=64
    movq    48(%rsp), %r11          # x
    movq    56(%rsp), %rax          # y
    leaq    (,%rdi,8), %r14         # row stride in bytes
    leaq    -3(%rdi), %r10          # vector loop limit

    # ---- Phase 1: A += u1 v1^T + u2 v2^T ; x += beta * A^T y ----
    movq    %rsi, %rbx
    xorq    %r12, %r12
.Li1:
    vbroadcastsd (%rdx,%r12,8), %ymm2      # u1[i]
    vbroadcastsd (%r8,%r12,8), %ymm3       # u2[i]
    vmulsd  (%rax,%r12,8), %xmm1, %xmm4    # beta*y[i]
    vbroadcastsd %xmm4, %ymm4
    xorq    %r13, %r13
    cmpq    %r10, %r13
    jge     .Lt1
.Lv1:
    vmulpd  (%rcx,%r13,8), %ymm2, %ymm5
    vmulpd  (%r9,%r13,8), %ymm3, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  (%rbx,%r13,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rbx,%r13,8)
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  (%r11,%r13,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%r13,8)
    addq    $4, %r13
    cmpq    %r10, %r13
    jl      .Lv1
.Lt1:
    cmpq    %rdi, %r13
    jge     .Ln1
.Ls1:
    vmulsd  (%rcx,%r13,8), %xmm2, %xmm5
    vmulsd  (%r9,%r13,8), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  (%rbx,%r13,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx,%r13,8)
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%r11,%r13,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%r13,8)
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Ls1
.Ln1:
    addq    %r14, %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Li1

    # ---- Phase 2: x += z ----
    movq    64(%rsp), %rax          # z
    xorq    %r13, %r13
    cmpq    %r10, %r13
    jge     .Lt2
.Lv2:
    vmovupd (%r11,%r13,8), %ymm5
    vaddpd  (%rax,%r13,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%r13,8)
    addq    $4, %r13
    cmpq    %r10, %r13
    jl      .Lv2
.Lt2:
    cmpq    %rdi, %r13
    jge     .Ld2
.Ls2:
    vmovsd  (%r11,%r13,8), %xmm5
    vaddsd  (%rax,%r13,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%r13,8)
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Ls2
.Ld2:

    # ---- Phase 3: w += alpha * A x ----
    movq    40(%rsp), %rax          # w
    movq    %rsi, %rbx
    xorq    %r12, %r12
.Li3:
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %r13, %r13
    cmpq    %r10, %r13
    jge     .Lr3
.Lv3:
    vmovupd (%rbx,%r13,8), %ymm6
    vmulpd  (%r11,%r13,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    addq    $4, %r13
    cmpq    %r10, %r13
    jl      .Lv3
.Lr3:
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    cmpq    %rdi, %r13
    jge     .Lf3
.Ls3:
    vmovsd  (%rbx,%r13,8), %xmm6
    vmulsd  (%r11,%r13,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Ls3
.Lf3:
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  (%rax,%r12,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rax,%r12,8)
    addq    %r14, %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Li3

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
