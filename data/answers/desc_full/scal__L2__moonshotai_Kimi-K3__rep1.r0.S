/* scal: x = a * x, elementwise, in place.
 *
 *   void scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   rdi = n (n >= 1)
 *   xmm0 = a
 *   rsi = x
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1        /* ymm1 = {a, a, a, a} */

    /* Process 16 doubles (4 YMM registers) per iteration. */
    movq %rdi, %rax
    shrq $4, %rax                    /* rax = n / 16 */
    testq %rax, %rax
    jz .Lrem16
.Lloop16:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd 64(%rsi), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4
    vmovupd 96(%rsi), %ymm5
    vmulpd %ymm1, %ymm5, %ymm5
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    vmovupd %ymm4, 64(%rsi)
    vmovupd %ymm5, 96(%rsi)
    addq $128, %rsi
    decq %rax
    jnz .Lloop16

.Lrem16:
    /* Handle the remaining (n % 16) elements, 4 at a time. */
    andq $15, %rdi
    movq %rdi, %rax
    shrq $2, %rax                    /* rax = (n % 16) / 4 */
    testq %rax, %rax
    jz .Lrem4
.Lloop4:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rax
    jnz .Lloop4

.Lrem4:
    /* Handle the last 0..3 elements one at a time. */
    andq $3, %rdi
    jz .Ldone
.Ltail:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .Ltail

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
