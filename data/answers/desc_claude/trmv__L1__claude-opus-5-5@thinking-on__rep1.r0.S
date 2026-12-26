# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
# y[i] = sum_{j=0..i} L[i*n+j] * x[j]

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        xorl    %r8d, %r8d              # i = 0
        movq    %rsi, %r9               # r9 = &L[i*n]
        leaq    (,%rdi,8), %r10         # row stride in bytes

.Lrow:
        leaq    1(%r8), %r11            # len = i + 1
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %eax, %eax              # j = 0

        movq    %r11, %rsi
        andq    $-8, %rsi               # len rounded down to multiple of 8
        testq   %rsi, %rsi
        jz      .Lblk4

.Lloop8:
        vmovupd (%r9,%rax,8), %ymm2
        vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r9,%rax,8), %ymm3
        vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .Lloop8

.Lblk4:
        movq    %r11, %rsi
        andq    $-4, %rsi
        cmpq    %rsi, %rax
        jae     .Lreduce
        vmovupd (%r9,%rax,8), %ymm2
        vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        cmpq    %r11, %rax
        jae     .Lstore
.Ltail:
        vmovsd  (%r9,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %r11, %rax
        jb      .Ltail

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)

        addq    %r10, %r9               # next row
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lrow

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
