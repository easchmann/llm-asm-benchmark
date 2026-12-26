    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorq    %r8, %r8                # i = 0
    movq    %rsi, %r9               # r9 = &L[i*n]
.Lrow:
    leaq    1(%r8), %r10            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm2, %ymm2, %ymm2     # acc1
    xorq    %rax, %rax              # j = 0

    movq    %r10, %r11
    andq    $-8, %r11               # len rounded down to multiple of 8
.Lvec8:
    cmpq    %r11, %rax
    jae     .Lvec8_done
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $8, %rax
    jmp     .Lvec8
.Lvec8_done:
    movq    %r10, %r11
    andq    $-4, %r11               # len rounded down to multiple of 4
    cmpq    %r11, %rax
    jae     .Lreduce
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
.Lreduce:
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lscalar:
    cmpq    %r10, %rax
    jae     .Lstore
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    leaq    (%r9,%rdi,8), %r9       # next row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
