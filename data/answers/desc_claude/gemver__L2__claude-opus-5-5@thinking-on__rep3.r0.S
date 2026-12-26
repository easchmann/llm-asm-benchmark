    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: w, x, y, z
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %rbp          # w
    movq    64(%rsp), %r10          # x
    movq    72(%rsp), %r11          # y
    movq    80(%rsp), %r15          # z

    vbroadcastsd %xmm0, %ymm0       # alpha
    vbroadcastsd %xmm1, %ymm1       # beta

    leaq    (,%rdi,8), %r13         # row stride in bytes
    movq    %rdi, %r14
    andq    $-4, %r14               # n rounded down to multiple of 4

    # ---- Step 1: A += u1 v1^T + u2 v2^T ----
    movq    %rsi, %rbx
    xorq    %r12, %r12
.L1i:
    vbroadcastsd (%rdx,%r12,8), %ymm2
    vbroadcastsd (%r8,%r12,8), %ymm3
    xorq    %rax, %rax
.L1v:
    cmpq    %r14, %rax
    jge     .L1s
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4
    vaddpd  (%rbx,%rax,8), %ymm4, %ymm4
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .L1v
.L1s:
    cmpq    %rdi, %rax
    jge     .L1e
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm4
    vaddsd  (%rbx,%rax,8), %xmm4, %xmm4
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rax,8)
    incq    %rax
    jmp     .L1s
.L1e:
    addq    %r13, %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L1i

    # ---- Step 2: x += beta * A^T y (row-wise), then x += z ----
    movq    %rsi, %rbx
    xorq    %r12, %r12
.L2i:
    vbroadcastsd (%r11,%r12,8), %ymm2   # y[i]
    xorq    %rax, %rax
.L2v:
    cmpq    %r14, %rax
    jge     .L2s
    vmulpd  (%rbx,%rax,8), %ymm1, %ymm4  # beta*A[i][j]
    vmulpd  %ymm2, %ymm4, %ymm4          # *y[i]
    vaddpd  (%r10,%rax,8), %ymm4, %ymm4  # + x[j]
    vmovupd %ymm4, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .L2v
.L2s:
    cmpq    %rdi, %rax
    jge     .L2e
    vmulsd  (%rbx,%rax,8), %xmm1, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r10,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rax,8)
    incq    %rax
    jmp     .L2s
.L2e:
    addq    %r13, %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L2i

    xorq    %rax, %rax
.L2zv:
    cmpq    %r14, %rax
    jge     .L2zs
    vmovupd (%r10,%rax,8), %ymm4
    vaddpd  (%r15,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .L2zv
.L2zs:
    cmpq    %rdi, %rax
    jge     .L2ze
    vmovsd  (%r10,%rax,8), %xmm4
    vaddsd  (%r15,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rax,8)
    incq    %rax
    jmp     .L2zs
.L2ze:

    # ---- Step 3: w += alpha * A x ----
    movq    %rsi, %rbx
    xorq    %r12, %r12
.L3i:
    vxorpd  %ymm6, %ymm6, %ymm6
    xorq    %rax, %rax
.L3v:
    cmpq    %r14, %rax
    jge     .L3h
    vmulpd  (%rbx,%rax,8), %ymm0, %ymm4  # alpha*A[i][j]
    vmulpd  (%r10,%rax,8), %ymm4, %ymm4  # *x[j]
    vaddpd  %ymm4, %ymm6, %ymm6
    addq    $4, %rax
    jmp     .L3v
.L3h:
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
.L3s:
    cmpq    %rdi, %rax
    jge     .L3e
    vmulsd  (%rbx,%rax,8), %xmm0, %xmm4
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    incq    %rax
    jmp     .L3s
.L3e:
    vaddsd  (%rbp,%r12,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rbp,%r12,8)
    addq    %r13, %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L3i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
