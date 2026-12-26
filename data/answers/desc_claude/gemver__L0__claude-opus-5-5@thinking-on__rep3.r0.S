    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: 8(%rsp)=w, 16=x, 24=y, 32=z
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # w
    movq    64(%rsp), %r11          # x
    movq    72(%rsp), %r13          # y
    movq    80(%rsp), %r14          # z

    vbroadcastsd %xmm1, %ymm1       # beta broadcast
    leaq    (,%rdi,8), %r15         # row stride in bytes
    movq    %rdi, %rbp
    andq    $-4, %rbp               # n rounded down to multiple of 4

# ---------- Phase 1: A += u1*v1^T + u2*v2^T ----------
    xorl    %ebx, %ebx
    movq    %rsi, %r12
.L1i:
    vbroadcastsd (%rdx,%rbx,8), %ymm2
    vbroadcastsd (%r8,%rbx,8), %ymm3
    xorl    %eax, %eax
.L1v:
    cmpq    %rbp, %rax
    jae     .L1s
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L1v
.L1s:
    cmpq    %rdi, %rax
    jae     .L1n
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm4
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
    jmp     .L1s
.L1n:
    addq    %r15, %r12
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .L1i

# ---------- Phase 2: x[i] += (beta*A[j][i])*y[j], j outer ----------
    xorl    %ebx, %ebx
    movq    %rsi, %r12
.L2j:
    vbroadcastsd (%r13,%rbx,8), %ymm7
    xorl    %eax, %eax
.L2v:
    cmpq    %rbp, %rax
    jae     .L2s
    vmulpd  (%r12,%rax,8), %ymm1, %ymm4
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  (%r11,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L2v
.L2s:
    cmpq    %rdi, %rax
    jae     .L2n
    vmulsd  (%r12,%rax,8), %xmm1, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  (%r11,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    jmp     .L2s
.L2n:
    addq    %r15, %r12
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .L2j

# ---------- Phase 3: x += z ----------
    xorl    %eax, %eax
.L3v:
    cmpq    %rbp, %rax
    jae     .L3s
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L3v
.L3s:
    cmpq    %rdi, %rax
    jae     .L3d
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    jmp     .L3s
.L3d:

# ---------- Phase 4: w[i] += (alpha*A[i][j])*x[j] ----------
    xorl    %ebx, %ebx
    movq    %rsi, %r12
.L4i:
    vmovsd  (%r10,%rbx,8), %xmm4
    xorl    %eax, %eax
.L4j:
    vmulsd  (%r12,%rax,8), %xmm0, %xmm5
    vmulsd  (%r11,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L4j
    vmovsd  %xmm4, (%r10,%rbx,8)
    addq    %r15, %r12
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .L4i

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
