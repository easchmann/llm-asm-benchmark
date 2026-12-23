/* void scal(long n, double a, double *x)
 *
 *   for (i = 0; i < n; i++)
 *       x[i] = a * x[i];
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1     /* ymm1 = {a, a, a, a} */

    movq    %rdi, %rcx
    shrq    $2, %rcx              /* rcx = n / 4 (vector iterations) */
    jz      .Ltail

    .p2align 4
.Lloop4:                          /* process 4 doubles per iteration */
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    andl    $3, %edi              /* edi = n % 4 (scalar iterations) */
    jz      .Ldone

    .p2align 4
.Lloop1:
    vmulsd  (%rsi), %xmm1, %xmm2  /* xmm2 = a * x[i] */
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decl    %edi
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
