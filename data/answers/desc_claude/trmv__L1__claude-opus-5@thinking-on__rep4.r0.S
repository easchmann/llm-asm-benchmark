    .text
    .globl trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#   y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
trmv:
    testq   %rdi, %rdi
    jle     .Lret

    xorq    %r8, %r8                # i = 0
    movq    %rsi, %r9               # row pointer = &L[i*n]

.Louter:
    leaq    1(%r8), %r10            # len = i + 1  (elements in this row)
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1
    xorq    %r11, %r11              # k = 0

    movq    %r10, %rax
    andq    $-8, %rax               # len8 = len & ~7
    jz      .Ltail4

.Lloop8:
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd 32(%r9,%r11,8), %ymm3
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
    cmpq    %rax, %r11
    jb      .Lloop8

.Ltail4:
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r10, %rax
    subq    %r11, %rax              # remaining elements
    cmpq    $4, %rax
    jb      .Lhsum
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11

.Lhsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = partial sum

    cmpq    %r10, %r11
    jae     .Lstore

.Lloop1:
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r10, %r11
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r9,%rdi,8), %r9       # advance to next row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Louter

    vzeroupper
.Lret:
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
