/* axpy: y = a*x + y   (double precision)
 *
 * void axpy(long n, double a, const double *x, double *y)
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        test    %rdi, %rdi
        jle     .Lret                   /* nothing to do for n <= 0 */

        vbroadcastsd %xmm0, %ymm0       /* ymm0 = { a, a, a, a } */

        xor     %eax, %eax              /* index i = 0 */

        /* ---- main loop: 16 doubles per iteration ---- */
        mov     %rdi, %rcx
        and     $-16, %rcx              /* rcx = n rounded down to 16 */
        jz      .Lhead4

        .p2align 4
.Lloop16:
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd 32(%rsi,%rax,8), %ymm2
        vmovupd 64(%rsi,%rax,8), %ymm3
        vmovupd 96(%rsi,%rax,8), %ymm4

        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4

        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  64(%rdx,%rax,8), %ymm3, %ymm3
        vaddpd  96(%rdx,%rax,8), %ymm4, %ymm4

        vmovupd %ymm1, (%rdx,%rax,8)
        vmovupd %ymm2, 32(%rdx,%rax,8)
        vmovupd %ymm3, 64(%rdx,%rax,8)
        vmovupd %ymm4, 96(%rdx,%rax,8)

        add     $16, %rax
        cmp     %rcx, %rax
        jb      .Lloop16

        /* ---- 4 doubles per iteration ---- */
.Lhead4:
        mov     %rdi, %rcx
        and     $-4, %rcx               /* rcx = n rounded down to 4 */
        cmp     %rcx, %rax
        jae     .Lhead1

        .p2align 4
.Lloop4:
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)
        add     $4, %rax
        cmp     %rcx, %rax
        jb      .Lloop4

        /* ---- scalar remainder ---- */
.Lhead1:
        cmp     %rdi, %rax
        jae     .Ldone

        .p2align 4
.Lloop1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)
        add     $1, %rax
        cmp     %rdi, %rax
        jb      .Lloop1

.Ldone:
        vzeroupper
.Lret:
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
