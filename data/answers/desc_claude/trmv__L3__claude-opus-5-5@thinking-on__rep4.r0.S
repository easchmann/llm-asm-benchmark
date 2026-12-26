    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorq    %r9, %r9                # i = 0
    movq    %rsi, %r8               # r8 = &L[i*n]
    leaq    (,%rdi,8), %r11         # row stride in bytes

.Lrow:
    leaq    1(%r9), %r10            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm2, %ymm2, %ymm2     # acc1
    xorq    %rax, %rax              # j = 0

    movq    %r10, %rsi
    andq    $-8, %rsi               # len rounded down to multiple of 8
.Lvec8:
    cmpq    %rsi, %rax
    jae     .Lvec4
    vmovupd   (%r8,%rax,8), %ymm1
    vmovupd 32(%r8,%rax,8), %ymm3
    vmulpd    (%rdx,%rax,8), %ymm1, %ymm1
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $8, %rax
    jmp     .Lvec8

.Lvec4:
    movq    %r10, %rsi
    andq    $-4, %rsi               # len rounded down to multiple of 4
    cmpq    %rsi, %rax
    jae     .Lhsum
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax

.Lhsum:
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %r10, %rax
    jae     .Lstore
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)
    addq    %r11, %r8               # next row
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
