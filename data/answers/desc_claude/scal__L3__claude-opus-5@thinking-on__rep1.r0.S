/* call-id: 268914 */
/* void scal(long n, double a, double *x)
 *   rdi = n, xmm0 = a, rsi = x
 * Multiply every element of x by a, in place.
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = { a, a, a, a } */
    movq    %rdi, %rax              /* rax = remaining element count */

    cmpq    $16, %rax
    jb      .Lblk4

    .p2align 4
.Lblk16:
    vmulpd  0(%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmulpd  64(%rsi), %ymm1, %ymm4
    vmulpd  96(%rsi), %ymm1, %ymm5
    vmovupd %ymm2, 0(%rsi)
    vmovupd %ymm3, 32(%rsi)
    vmovupd %ymm4, 64(%rsi)
    vmovupd %ymm5, 96(%rsi)
    addq    $128, %rsi
    subq    $16, %rax
    cmpq    $16, %rax
    jae     .Lblk16

.Lblk4:
    cmpq    $4, %rax
    jb      .Ltail

    .p2align 4
.Lblk4loop:
    vmulpd  (%rsi), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lblk4loop

.Ltail:
    testq   %rax, %rax
    jz      .Ldone

    .p2align 4
.Ltailloop:
    vmulsd  (%rsi), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Ltailloop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
