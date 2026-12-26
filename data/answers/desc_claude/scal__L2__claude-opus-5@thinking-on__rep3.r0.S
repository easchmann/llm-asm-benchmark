/* scal: x = a * x  (double precision, in place)
 *
 * void scal(long n, double a, double *x)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *
 * x86-64 System V, SSE2/AVX/AVX2 (no AVX-512)
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi
        jle     .Ldone                  /* n <= 0: nothing to do */

        /* broadcast scalar a across ymm0 */
        vbroadcastsd %xmm0, %ymm0

        movq    %rdi, %rcx              /* rcx = remaining element count */

        /* ---- main loop: 16 doubles (4 x ymm) per iteration ---- */
.L16:
        cmpq    $16, %rcx
        jb      .L8
        vmulpd  (%rsi), %ymm0, %ymm1
        vmulpd  32(%rsi), %ymm0, %ymm2
        vmulpd  64(%rsi), %ymm0, %ymm3
        vmulpd  96(%rsi), %ymm0, %ymm4
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        vmovupd %ymm3, 64(%rsi)
        vmovupd %ymm4, 96(%rsi)
        addq    $128, %rsi
        subq    $16, %rcx
        jmp     .L16

        /* ---- 8 doubles (2 x ymm) ---- */
.L8:
        cmpq    $8, %rcx
        jb      .L4
        vmulpd  (%rsi), %ymm0, %ymm1
        vmulpd  32(%rsi), %ymm0, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rcx

        /* ---- 4 doubles (1 x ymm) ---- */
.L4:
        cmpq    $4, %rcx
        jb      .L2
        vmulpd  (%rsi), %ymm0, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rcx

        /* ---- 2 doubles (1 x xmm) ---- */
.L2:
        cmpq    $2, %rcx
        jb      .L1
        vmulpd  (%rsi), %xmm0, %xmm1
        vmovupd %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rcx

        /* ---- trailing single element ---- */
.L1:
        testq   %rcx, %rcx
        je      .Ldone
        vmulsd  (%rsi), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
