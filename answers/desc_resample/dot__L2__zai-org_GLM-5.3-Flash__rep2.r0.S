# double dot(long n, const double *x, const double *y)
# System V AMD64: n = rdi, x = rsi, y = rdx, return in xmm0
# Uses AVX (256-bit) for the bulk loop, scalar tail for the remainder.

        .text
        .globl  dot
        .type   dot, @function
dot:
        # accumulator xmm0 = 0.0
        vxorpd  %xmm0, %xmm0, %xmm0

        # rax = running index i, starting at 0
        xorl    %eax, %eax

        # r8 = n rounded down to a multiple of 4 = end index of vector loop
        movq    %rdi, %r8
        andq    $-4, %r8

        cmpq    %r8, %rax
        jae     .Lscalar

.Lvec_loop:
        vmovupd (%rsi,%rax,8), %ymm1     # load x[i .. i+3]
        vmovupd (%rdx,%rax,8), %ymm2     # load y[i .. i+3]
        vmulpd  %ymm2, %ymm1, %ymm1      # x[i..i+3] * y[i..i+3]
        vaddpd  %ymm1, %ymm0, %ymm0      # accumulate
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lvec_loop

.Lscalar:
        cmpq    %rdi, %rax
        jae     .Ldone

.Lscalar_loop:
        vmovsd  (%rsi,%rax,8), %xmm1     # load x[i]
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1   # x[i] * y[i]
        vaddsd  %xmm1, %xmm0, %xmm0      # accumulate
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
