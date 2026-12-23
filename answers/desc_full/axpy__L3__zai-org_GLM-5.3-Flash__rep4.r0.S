# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i]  for i = 0 .. n-1
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx

    .text
    .globl axpy
    .type   axpy, @function
axpy:
    # Broadcast the scalar a across a full YMM register:
    # xmm0 = { a, a }        (VMOVDDUP, AVX)
    # ymm0 = { a, a, a, a }   (VINSERTF128, AVX)
    vmovddup    %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # Main vector loop: 8 doubles (4 x YMM) per iteration
    cmp     $8, %rdi
    jb      .Lscalar
.Lvec8:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1      # a * x[0..3]
    vaddpd  (%rdx), %ymm1, %ymm1     # + y[0..3]
    vmovupd %ymm1, (%rdx)

    vmovupd 32(%rsi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2      # a * x[4..7]
    vaddpd  32(%rdx), %ymm2, %ymm2   # + y[4..7]
    vmovupd %ymm2, 32(%rdx)

    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rdi
    cmp     $8, %rdi
    jae     .Lvec8

.Lscalar:
    # Scalar remainder loop: 1 double per iteration
    test    %rdi, %rdi
    jz      .Ldone
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   axpy, . - axpy
