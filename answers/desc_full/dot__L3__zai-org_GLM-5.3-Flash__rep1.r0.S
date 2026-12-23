# double dot(long n, const double *x, const double *y)
# System V AMD64: n = rdi, x = rsi, y = rdx, return in xmm0
# Uses AVX (256-bit SIMD), no FMA, no AVX-512.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # zero the 256-bit accumulator
    vxorpd  %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # number of elements processed in full 4-double vectors
    movl    %edi, %r8d
    andl    $-4, %r8d               # r8d = n & ~3 (floor to multiple of 4)

    xorl    %eax, %eax              # element index i = 0

.Lvector_loop:
    cmpl    %r8d, %eax
    jae     .Ltail

    vmovupd (%rsi,%rax,8), %ymm1    # x[i .. i+3]
    vmovupd (%rdx,%rax,8), %ymm2    # y[i .. i+3]
    vmulpd  %ymm1, %ymm2, %ymm1     # x*y
    vaddpd  %ymm1, %ymm0, %ymm0     # acc += x*y
    addq    $4, %rax
    jmp     .Lvector_loop

.Ltail:
    # handle remaining 0..3 elements scalar
.Lscalar_loop:
    cmpl    %edi, %eax
    jae     .Ldone

    vmovsd  (%rsi,%rax,8), %xmm1    # x[i]
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1   # x[i]*y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += product
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    # horizontal sum: sum the 4 lanes of ymm0 down to a single double in xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm0, %xmm1      # xmm1 = [a1+a3, a0+a2]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = total sum

    vzeroupper
    ret
.Lsize_dot:
    .size   dot, .Lsize_dot-dot
