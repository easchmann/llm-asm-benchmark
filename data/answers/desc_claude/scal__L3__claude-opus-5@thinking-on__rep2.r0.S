    .text
    .globl  scal
    .type   scal, @function

/* void scal(long n, double a, double *x)
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 * x[i] = a * x[i]  for i in [0, n)
 */
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0        /* ymm0 = {a,a,a,a} */
    movq    %rdi, %rax               /* remaining count */

    /* ---- main loop: 16 doubles (128 bytes) per iteration ---- */
    cmpq    $16, %rax
    jb      .Lchk4
.Lloop16:
    vmulpd    (%rsi), %ymm0, %ymm1
    vmulpd  32(%rsi), %ymm0, %ymm2
    vmulpd  64(%rsi), %ymm0, %ymm3
    vmulpd  96(%rsi), %ymm0, %ymm4
    vmovupd %ymm1,   (%rsi)
    vmovupd %ymm2, 32(%rsi)
    vmovupd %ymm3, 64(%rsi)
    vmovupd %ymm4, 96(%rsi)
    addq    $128, %rsi
    subq    $16, %rax
    cmpq    $16, %rax
    jae     .Lloop16

    /* ---- 4 doubles (32 bytes) per iteration ---- */
.Lchk4:
    cmpq    $4, %rax
    jb      .Lchk1
.Lloop4:
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lloop4

    /* ---- scalar remainder (0..3 elements) ---- */
.Lchk1:
    testq   %rax, %rax
    jz      .Ldone
.Lloop1:
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
