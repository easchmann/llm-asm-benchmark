    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j]
trmv:
    xorq    %r8, %r8                # i = 0
    movq    %rsi, %r9               # r9 = &L[i*n]
    leaq    (,%rdi,8), %rax         # row stride in bytes

.Louter:
    leaq    1(%r8), %r10            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %r11, %r11              # j = 0

    movq    %r10, %rsi
    andq    $-8, %rsi               # len rounded down to a multiple of 8
    testq   %rsi, %rsi
    jz      .L4

.L8:
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r9,%r11,8), %ymm3
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
    cmpq    %rsi, %r11
    jb      .L8

.L4:
    movq    %r10, %rsi
    andq    $-4, %rsi               # len rounded down to a multiple of 4
    cmpq    %rsi, %r11
    jae     .Lred
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11

.Lred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %r10, %r11
    jae     .Lstore
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %rax, %r9               # next row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Louter

    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
