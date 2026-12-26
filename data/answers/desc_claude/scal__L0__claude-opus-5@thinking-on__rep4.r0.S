/* scal: x[i] = a * x[i]  for i in [0, n)
 * void scal(long n, double a, double *x)
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 * x86-64 System V, SSE2/AVX/AVX2 (no AVX-512)
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi
        jle     .Lret                   /* nothing to do for n <= 0 */

        vbroadcastsd %xmm0, %ymm1       /* ymm1 = { a, a, a, a } */
        movq    %rdi, %rax              /* remaining element count */

        cmpq    $16, %rax
        jb      .Lchk4

        .p2align 4
.Lloop16:
        vmulpd  (%rsi),    %ymm1, %ymm2
        vmulpd  32(%rsi),  %ymm1, %ymm3
        vmulpd  64(%rsi),  %ymm1, %ymm4
        vmulpd  96(%rsi),  %ymm1, %ymm5
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        vmovupd %ymm4, 64(%rsi)
        vmovupd %ymm5, 96(%rsi)
        addq    $128, %rsi
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lloop16

.Lchk4:
        cmpq    $4, %rax
        jb      .Lchk1

        .p2align 4
.Lloop4:
        vmulpd  (%rsi), %ymm1, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lloop4

.Lchk1:
        testq   %rax, %rax
        je      .Ldone

        .p2align 4
.Lloop1:
        vmulsd  (%rsi), %xmm0, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lloop1

.Ldone:
        vzeroupper
.Lret:
        ret

        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
