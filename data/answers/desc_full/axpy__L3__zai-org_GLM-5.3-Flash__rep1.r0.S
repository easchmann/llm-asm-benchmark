# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i]  for i in [0, n)
#
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx
#
# Strategy: AVX (256-bit) processed 8 doubles per iteration,
# then 128-bit pairs, then a scalar remainder.

    .text
    .globl axpy
    .type  axpy, @function
    .p2align 4
axpy:
    test  %rdi, %rdi
    jle   .Ldone                 # defensive: n <= 0, nothing to do

    vbroadcastsd %xmm0, %ymm0    # xsd: broadcast scalar a to all lanes

.Lloop8:
    cmp   $8, %rdi
    jb    .Ltail

    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1   # xmm? no: ymm a*x
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd (%rdx), %ymm1, %ymm1  # + y
    vaddpd 32(%rdx), %ymm2, %ymm2
    vmovupd %ymm1, (%rdx)
    vmovupd %ymm2, 32(%rdx)

    add   $64, %rsi
    add   $64, %rdx
    sub   $8, %rdi
    jmp   .Lloop8

.Ltail:
    cmp   $2, %rdi
    jb    .Lscalar

    vmovupd (%rsi), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1   # a * x (2 doubles)
    vaddpd (%rdx), %xmm1, %xmm1  # + y
    vmovupd %xmm1, (%rdx)

    add   $16, %rsi
    add   $16, %rdx
    sub   $2, %rdi
    jmp   .Ltail

.Lscalar:
    test  %rdi, %rdi
    jz    .Ldone

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1   # a * x
    vaddsd (%rdx), %xmm1, %xmm1  # + y
    vmovsd %xmm1, (%rdx)

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack, "", @progbits
