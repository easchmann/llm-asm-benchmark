/* void scal(long n, double a, double *x)
 * Computes x[i] = a * x[i] for i in [0, n).
 * System V AMD64: n -> rdi, a -> xmm0, x -> rsi.
 */
    .text
    .globl scal
    .type   scal, @function
scal:
    /* Broadcast the scalar a to all lanes of ymm0 (low lane already holds a). */
    vbroadcastsd %xmm0, %ymm0

    /* Process 16 doubles (4 x 4 doubles) per iteration while possible. */
    cmp     $16, %rdi
    jb      .Ltail

.Lloop16:
    vmulpd  0(%rsi),  %ymm0, %ymm1
    vmulpd  32(%rsi), %ymm0, %ymm2
    vmulpd  64(%rsi), %ymm0, %ymm3
    vmulpd  96(%rsi), %ymm0, %ymm4
    vmovupd %ymm1, 0(%rsi)
    vmovupd %ymm2, 32(%rsi)
    vmovupd %ymm3, 64(%rsi)
    vmovupd %ymm4, 96(%rsi)
    add     $128, %rsi
    sub     $16, %rdi
    cmp     $16, %rdi
    jae     .Lloop16

.Ltail:
    /* Handle the remaining 0..15 elements one by one (scalar doubles). */
    test    %rdi, %rdi
    je      .Ldone
.Lloop1:
    vmulsd  (%rsi), %xmm0, %xmm1    /* xmm1 = a * x[i] */
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    sub     $1, %rdi
    jne     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
