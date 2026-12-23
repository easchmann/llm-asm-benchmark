    .text
    .globl trmv
    .type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorq    %r9, %r9                # i = 0
    movq    %rsi, %r8               # r8 = row pointer L + i*n
.Lrow:
    leaq    1(%r9), %r10            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax              # j = 0
    movq    %r10, %r11
    andq    $-8, %r11               # limit8
    jz      .Lv4
.Lv8:
    vmovupd (%r8,%rax,8), %ymm2
    vmovupd 32(%r8,%rax,8), %ymm3
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .Lv8
.Lv4:
    movq    %r10, %r11
    andq    $-4, %r11               # limit4
    cmpq    %r11, %rax
    jae     .Lred
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
.Lred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %r10, %rax
    jae     .Lstore
.Ls1:
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    cmpq    %r10, %rax
    jb      .Ls1
.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)
    leaq    (%r8,%rdi,8), %r8       # next row
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
