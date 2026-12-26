# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], i = 0..n-1
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # Broadcast the scalar a into all lanes of ymm0.
    # (The original code used xmm0 directly as ymm0, whose upper lanes
    # contained garbage, which corrupted every vectorized lane.)
    vbroadcastsd  %xmm0, %ymm0

    # Process 8 doubles (2 x 4-wide AVX vectors) per iteration.
    # Unaligned vmovupd is used so no alignment assumptions are made.
.Lloop8:
    cmp  $8, %rdi
    jb   .Ltail

    vmovupd    (%rsi), %ymm1
    vmovupd  32(%rsi), %ymm2

    vmulpd     %ymm0, %ymm1, %ymm1     # a * x[0..3]
    vmulpd     %ymm0, %ymm2, %ymm2     # a * x[4..7]

    vaddpd     (%rdx), %ymm1, %ymm1    # + y[0..3]
    vaddpd   32(%rdx), %ymm2, %ymm2    # + y[4..7]

    vmovupd    %ymm1, (%rdx)
    vmovupd    %ymm2, 32(%rdx)

    add  $64, %rsi
    add  $64, %rdx
    sub  $8,  %rdi
    jmp  .Lloop8

.Ltail:
    test %rdi, %rdi
    je   .Ldone

    # Scalar remainder, one double at a time.
.Lloop1:
    vmovsd     (%rsi), %xmm1
    vmulsd     %xmm0, %xmm1, %xmm1
    vaddsd     (%rdx), %xmm1, %xmm1
    vmovsd     %xmm1, (%rdx)

    add  $8, %rsi
    add  $8, %rdx
    dec  %rdi
    jnz  .Lloop1

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
