/* void scal(long n, double a, double *x)
 *   x[i] = a * x[i]   for i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   n -> %rdi
 *   a -> %xmm0
 *   x -> %rsi
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1       /* ymm1 = (a, a, a, a) */

    movq    %rdi, %rdx
    shrq    $3, %rdx                /* rdx = number of full 8-double blocks */
    je      .Ltry4

    .p2align 4
.Lloop8:                            /* 8 doubles per iteration */
    vmulpd  (%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    addq    $64, %rsi
    decq    %rdx
    jne     .Lloop8

.Ltry4:                             /* one more 4-double block if bit 2 of n set */
    testl   $4, %edi
    je      .Ltail
    vmulpd  (%rsi), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi

.Ltail:                             /* remaining 0..3 doubles */
    andl    $3, %edi
    je      .Ldone

    .p2align 4
.Lloop1:
    vmulsd  (%rsi), %xmm0, %xmm2    /* xmm2 = a * x[i]; %xmm0 (a) preserved */
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decl    %edi
    jne     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
