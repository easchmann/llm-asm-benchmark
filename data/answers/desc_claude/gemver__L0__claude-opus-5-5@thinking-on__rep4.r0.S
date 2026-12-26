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

    movq    56(%rsp), %r10          # w
    movq    64(%rsp), %r11          # x
    movq    72(%rsp), %r12          # y
    movq    80(%rsp), %r13          # z

    vbroadcastsd %xmm0, %ymm14      # alpha
    vbroadcastsd %xmm1, %ymm15      # beta

    movq    %rdi, %r14
    andq    $-4, %r14               # n4 = n & ~3
    leaq    (,%rdi,8), %r15         # row stride in bytes

# ---------------- Phase 1: A += u1*v1^T + u2*v2^T ----------------
    movq    %rsi, %rax
    xorl    %ebx, %ebx
.L1i:
    vbroadcastsd (%rdx,%rbx,8), %ymm2
    vbroadcastsd (%r8,%rbx,8), %ymm3
    xorl    %ebp, %ebp
    cmpq    %r14, %rbp
    jge     .L1tail
.L1v:
    vmovupd (%rax,%rbp,8), %ymm4
    vmulpd  (%rcx,%rbp,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  (%r9,%rbp,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%rbp,8)
    addq    $4, %rbp
    cmpq    %r14, %rbp
    jl      .L1v
.L1tail:
    cmpq    %rdi, %rbp
    jge     .L1next
.L1s:
    vmovsd  (%rax,%rbp,8), %xmm4
    vmulsd  (%rcx,%rbp,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r9,%rbp,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L1s
.L1next:
    addq    %r15, %rax
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L1i

# ---------------- Phase 2: x[i] += beta*A[j][i]*y[j] ----------------
    movq    %rsi, %rax
    xorl    %ebx, %ebx              # j
.L2j:
    vbroadcastsd (%r12,%rbx,8), %ymm2
    xorl    %ebp, %ebp              # i
    cmpq    %r14, %rbp
    jge     .L2tail
.L2v:
    vmulpd  (%rax,%rbp,8), %ymm15, %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r11,%rbp,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbp,8)
    addq    $4, %rbp
    cmpq    %r14, %rbp
    jl      .L2v
.L2tail:
    cmpq    %rdi, %rbp
    jge     .L2next
.L2s:
    vmulsd  (%rax,%rbp,8), %xmm15, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r11,%rbp,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L2s
.L2next:
    addq    %r15, %rax
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L2j

# ---------------- Phase 3: x[i] += z[i] ----------------
    xorl    %ebx, %ebx
.L3:
    vmovsd  (%r11,%rbx,8), %xmm4
    vaddsd  (%r13,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L3

# ---------------- Phase 4: w[i] += alpha*A[i][j]*x[j] ----------------
    movq    %rsi, %rax              # row i pointer
    xorl    %ebx, %ebx              # i
.L4blk:
    leaq    4(%rbx), %rcx
    cmpq    %rdi, %rcx
    jg      .L4rem
    leaq    (%rax,%r15), %rdx       # row i+1
    leaq    (%rdx,%r15), %r8        # row i+2
    leaq    (%r8,%r15), %r9         # row i+3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmovsd  8(%r10,%rbx,8), %xmm5
    vmovsd  16(%r10,%rbx,8), %xmm6
    vmovsd  24(%r10,%rbx,8), %xmm7
    xorl    %ebp, %ebp
.L4bj:
    vmovsd  (%r11,%rbp,8), %xmm8
    vmulsd  (%rax,%rbp,8), %xmm0, %xmm9
    vmulsd  (%rdx,%rbp,8), %xmm0, %xmm10
    vmulsd  (%r8,%rbp,8), %xmm0, %xmm11
    vmulsd  (%r9,%rbp,8), %xmm0, %xmm12
    vmulsd  %xmm8, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm8, %xmm11, %xmm11
    vmulsd  %xmm8, %xmm12, %xmm12
    vaddsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm11, %xmm6, %xmm6
    vaddsd  %xmm12, %xmm7, %xmm7
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L4bj
    vmovsd  %xmm4, (%r10,%rbx,8)
    vmovsd  %xmm5, 8(%r10,%rbx,8)
    vmovsd  %xmm6, 16(%r10,%rbx,8)
    vmovsd  %xmm7, 24(%r10,%rbx,8)
    leaq    (%r9,%r15), %rax        # row i+4
    movq    %rcx, %rbx
    jmp     .L4blk
.L4rem:
    cmpq    %rdi, %rbx
    jge     .Ldone
.L4ri:
    vmovsd  (%r10,%rbx,8), %xmm4
    xorl    %ebp, %ebp
.L4rj:
    vmulsd  (%rax,%rbp,8), %xmm0, %xmm9
    vmulsd  (%r11,%rbp,8), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L4rj
    vmovsd  %xmm4, (%r10,%rbx,8)
    addq    %r15, %rax
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L4ri

.Ldone:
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
