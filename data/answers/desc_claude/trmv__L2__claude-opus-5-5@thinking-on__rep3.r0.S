    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    testq   %rdi, %rdi
    jle     .Lret
    xorq    %r9, %r9                # i = 0
    leaq    (,%rdi,8), %r10         # row stride in bytes
.Lrow:
    leaq    1(%r9), %r11            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax              # j = 0
    movq    %r11, %r8
    andq    $-8, %r8                # len rounded down to 8
    jz      .Lchk4
.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %r8, %rax
    jb      .Lloop8
.Lchk4:
    movq    %r11, %r8
    andq    $-4, %r8                # len rounded down to 4
    cmpq    %r8, %rax
    jae     .Lreduce
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ltail:
    cmpq    %r11, %rax
    jae     .Lstore
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail
.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)
    addq    %r10, %rsi              # next row
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow
    vzeroupper
.Lret:
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
