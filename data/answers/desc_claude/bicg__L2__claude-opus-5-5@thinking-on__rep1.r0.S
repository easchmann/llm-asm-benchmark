    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10           # r

    # s[j] = 0 for j < m
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzero

    movq    %rdi, %r11
    andq    $-4, %r11               # m rounded down to multiple of 4

.Lrow:
    vbroadcastsd (%r10), %ymm1      # r[i]
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for q[i]
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Lreduce
.Lvec:
    vmovupd (%rdx,%rax,8), %ymm3    # A[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)    # s[j] += A[i][j]*r[i]
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # acc += A[i][j]*p[j]
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvec
.Lreduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    cmpq    %rdi, %rax
    jae     .Ldone
.Lscalar:
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar
.Ldone:
    vmovsd  %xmm2, (%r8)            # q[i]
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx     # next row of A
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
