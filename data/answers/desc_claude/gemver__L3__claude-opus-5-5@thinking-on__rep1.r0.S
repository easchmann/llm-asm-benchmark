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
    movq    64(%rsp), %r12          # y
    movq    72(%rsp), %r13          # z

    movq    %rdi, %rax
    andq    $-4, %rax               # vector bound

    # ---- Phase 1: A += u1 v1^T + u2 v2^T ; x += beta * A^T y (fused, row-wise)
    xorl    %ebx, %ebx              # i
    movq    %rsi, %r14              # row pointer
.Lrow1:
    vbroadcastsd (%rdx,%rbx,8), %ymm2       # u1[i]
    vbroadcastsd (%r8,%rbx,8), %ymm3        # u2[i]
    vmulsd  (%r12,%rbx,8), %xmm1, %xmm4     # beta*y[i]
    vbroadcastsd %xmm4, %ymm4
    xorl    %r15d, %r15d
.Lv1:
    cmpq    %rax, %r15
    jge     .Ls1
    vmulpd  (%rcx,%r15,8), %ymm2, %ymm5
    vmulpd  (%r9,%r15,8), %ymm3, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  (%r14,%r15,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%r15,8)
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  (%r11,%r15,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .Lv1
.Ls1:
    cmpq    %rdi, %r15
    jge     .Lrow1end
    vmulsd  (%rcx,%r15,8), %xmm2, %xmm5
    vmulsd  (%r9,%r15,8), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  (%r14,%r15,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%r15,8)
    vmulsd  %xmm4, %xmm5, %xmm6
    vaddsd  (%r11,%r15,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%r15,8)
    incq    %r15
    jmp     .Ls1
.Lrow1end:
    leaq    (%r14,%rdi,8), %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow1

    # ---- Phase 2: x += z
    xorl    %r15d, %r15d
.Lv2:
    cmpq    %rax, %r15
    jge     .Ls2
    vmovupd (%r11,%r15,8), %ymm5
    vaddpd  (%r13,%r15,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .Lv2
.Ls2:
    cmpq    %rdi, %r15
    jge     .Lphase3
    vmovsd  (%r11,%r15,8), %xmm5
    vaddsd  (%r13,%r15,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%r15,8)
    incq    %r15
    jmp     .Ls2

    # ---- Phase 3: w += alpha * A x
.Lphase3:
    xorl    %ebx, %ebx
    movq    %rsi, %r14
.Lrow3:
    vxorpd  %ymm5, %ymm5, %ymm5
    xorl    %r15d, %r15d
.Lv3:
    cmpq    %rax, %r15
    jge     .Lred3
    vmovupd (%r14,%r15,8), %ymm6
    vmulpd  (%r11,%r15,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    addq    $4, %r15
    jmp     .Lv3
.Lred3:
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
.Ls3:
    cmpq    %rdi, %r15
    jge     .Lrow3end
    vmovsd  (%r14,%r15,8), %xmm6
    vmulsd  (%r11,%r15,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %r15
    jmp     .Ls3
.Lrow3end:
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  (%r10,%rbx,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%rbx,8)
    leaq    (%r14,%rdi,8), %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow3

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
