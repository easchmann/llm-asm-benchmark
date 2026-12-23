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

    leaq    (,%rdi,8), %rbp         # row stride in bytes

    # ---------------- Phase 1: A += u1*v1' + u2*v2' ----------------
    movq    %rdi, %r15
    andq    $-4, %r15               # n & ~3
    movq    %rsi, %r14              # row pointer
    xorl    %ebx, %ebx
.Lp1_row:
    vbroadcastsd (%rdx,%rbx,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%rbx,8), %ymm3    # u2[i]
    xorl    %eax, %eax
.Lp1_vec:
    cmpq    %r15, %rax
    jae     .Lp1_scal
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_vec
.Lp1_scal:
    cmpq    %rdi, %rax
    jae     .Lp1_next
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp1_scal
.Lp1_next:
    addq    %rbp, %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp1_row

    # ---------------- Phase 2: x += beta*A'*y; x += z ----------------
    vbroadcastsd %xmm1, %ymm9       # beta
    xorl    %ebx, %ebx
.Lc16:
    leaq    16(%rbx), %r15
    cmpq    %rdi, %r15
    ja      .Lc4
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    leaq    (%rsi,%rbx,8), %r14
    xorl    %eax, %eax
.Lc16_j:
    vbroadcastsd (%r12,%rax,8), %ymm2
    vmulpd  (%r14), %ymm2, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  32(%r14), %ymm2, %ymm8
    vaddpd  %ymm8, %ymm5, %ymm5
    vmulpd  64(%r14), %ymm2, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6
    vmulpd  96(%r14), %ymm2, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    addq    %rbp, %r14
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lc16_j
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  (%r11,%rbx,8), %ymm4, %ymm4
    vaddpd  (%r13,%rbx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbx,8)
    vmulpd  %ymm9, %ymm5, %ymm5
    vaddpd  32(%r11,%rbx,8), %ymm5, %ymm5
    vaddpd  32(%r13,%rbx,8), %ymm5, %ymm5
    vmovupd %ymm5, 32(%r11,%rbx,8)
    vmulpd  %ymm9, %ymm6, %ymm6
    vaddpd  64(%r11,%rbx,8), %ymm6, %ymm6
    vaddpd  64(%r13,%rbx,8), %ymm6, %ymm6
    vmovupd %ymm6, 64(%r11,%rbx,8)
    vmulpd  %ymm9, %ymm7, %ymm7
    vaddpd  96(%r11,%rbx,8), %ymm7, %ymm7
    vaddpd  96(%r13,%rbx,8), %ymm7, %ymm7
    vmovupd %ymm7, 96(%r11,%rbx,8)
    addq    $16, %rbx
    jmp     .Lc16
.Lc4:
    leaq    4(%rbx), %r15
    cmpq    %rdi, %r15
    ja      .Lc1
    vxorpd  %ymm4, %ymm4, %ymm4
    leaq    (%rsi,%rbx,8), %r14
    xorl    %eax, %eax
.Lc4_j:
    vbroadcastsd (%r12,%rax,8), %ymm2
    vmulpd  (%r14), %ymm2, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    %rbp, %r14
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lc4_j
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  (%r11,%rbx,8), %ymm4, %ymm4
    vaddpd  (%r13,%rbx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbx,8)
    addq    $4, %rbx
    jmp     .Lc4
.Lc1:
    cmpq    %rdi, %rbx
    jae     .Lp3
    vxorpd  %xmm4, %xmm4, %xmm4
    leaq    (%rsi,%rbx,8), %r14
    xorl    %eax, %eax
.Lc1_j:
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  (%r14), %xmm2, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    addq    %rbp, %r14
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lc1_j
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  (%r11,%rbx,8), %xmm4, %xmm4
    vaddsd  (%r13,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbx,8)
    incq    %rbx
    jmp     .Lc1

    # ---------------- Phase 3: w += alpha*A*x ----------------
.Lp3:
    movq    %rdi, %r15
    andq    $-8, %r15               # n & ~7
    movq    %rdi, %rdx
    andq    $-4, %rdx               # n & ~3
    movq    %rsi, %r14
    xorl    %ebx, %ebx
.Lp3_row:
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xorl    %eax, %eax
.Lp3_v8:
    cmpq    %r15, %rax
    jae     .Lp3_v4
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd  (%r11,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd 32(%r14,%rax,8), %ymm3
    vmulpd  32(%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    addq    $8, %rax
    jmp     .Lp3_v8
.Lp3_v4:
    cmpq    %rdx, %rax
    jae     .Lp3_h
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd  (%r11,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rax
.Lp3_h:
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
.Lp3_s:
    cmpq    %rdi, %rax
    jae     .Lp3_fin
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  (%r11,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    incq    %rax
    jmp     .Lp3_s
.Lp3_fin:
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%r10,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rbx,8)
    addq    %rbp, %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp3_row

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
