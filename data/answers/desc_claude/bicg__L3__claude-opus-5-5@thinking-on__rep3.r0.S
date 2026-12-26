    .text
    .globl bicg
    .type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10          # r
    pushq   %rbx

    movq    %rdi, %rbx
    andq    $-4, %rbx              # m4 = m & ~3

    # ---- zero s ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lzt
.Lzv:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lzv
.Lzt:
    cmpq    %rdi, %rax
    jae     .Lzdone
.Lzs:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzs
.Lzdone:

    xorl    %r11d, %r11d           # i = 0
.Lrow:
    vbroadcastsd (%r10,%r11,8), %ymm1   # r[i]
    vxorpd  %ymm0, %ymm0, %ymm0         # acc for q[i]
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lred
.Lvec:
    vmovupd (%rdx,%rax,8), %ymm2        # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)        # s[j] += A*r[i]
    vmulpd  (%r9,%rax,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0         # acc += A*p[j]
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvec
.Lred:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    cmpq    %rdi, %rax
    jae     .Lstore
.Lscalar:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar
.Lstore:
    vmovsd  %xmm0, (%r8,%r11,8)         # q[i]
    leaq    (%rdx,%rdi,8), %rdx         # next row
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
