/* call-id: 570839 */
/* void scal(long n, double a, double *x)
 *   rdi = n, xmm0 = a, rsi = x
 *   x[i] <- a * x[i]  for i in [0, n)
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi
        jle     .Ldone                  /* nothing to do for n <= 0 */

        vbroadcastsd %xmm0, %ymm1       /* ymm1 = { a, a, a, a } */
        movq    %rdi, %rax              /* rax = remaining elements */

        /* ---- main loop: 16 doubles (128 bytes) per iteration ---- */
.L16:
        cmpq    $16, %rax
        jl      .L4
        vmulpd    (%rsi), %ymm1, %ymm2
        vmulpd  32(%rsi), %ymm1, %ymm3
        vmulpd  64(%rsi), %ymm1, %ymm4
        vmulpd  96(%rsi), %ymm1, %ymm5
        vmovupd %ymm2,   (%rsi)
        vmovupd %ymm3, 32(%rsi)
        vmovupd %ymm4, 64(%rsi)
        vmovupd %ymm5, 96(%rsi)
        addq    $128, %rsi
        subq    $16, %rax
        jmp     .L16

        /* ---- 4 doubles (32 bytes) per iteration ---- */
.L4:
        cmpq    $4, %rax
        jl      .L1
        vmulpd  (%rsi), %ymm1, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        jmp     .L4

        /* ---- scalar tail (0..3 elements) ---- */
.L1:
        testq   %rax, %rax
        je      .Lend
.L1loop:
        vmulsd  (%rsi), %xmm0, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .L1loop

.Lend:
        vzeroupper
.Ldone:
        ret
        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
