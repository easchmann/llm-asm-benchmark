/*  void axpy(long n, double a, const double *x, double *y)
 *
 *  System V AMD64 ABI:
 *      %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 *  Computes  y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        vbroadcastsd    %xmm0, %ymm7            /* ymm7 = a,a,a,a,a,a,a,a */
        xorl            %r8d, %r8d              /* i = 0 */

        /* ---- main loop: 8 elements per iteration ---- */
        movq            %rdi, %r9
        shrq            $3, %r9                 /* r9 = n / 8 */
        je              .Lrest

        .p2align 4
.Lloop8:
        vmovupd         0(%rsi,%r8,8), %ymm0
        vmovupd         32(%rsi,%r8,8), %ymm1
        vmovupd         0(%rdx,%r8,8), %ymm2
        vmovupd         32(%rdx,%r8,8), %ymm3

        vmulpd          %ymm7, %ymm0, %ymm0     /* a * x[i..i+3]   */
        vmulpd          %ymm7, %ymm1, %ymm1     /* a * x[i+4..i+7] */
        vaddpd          %ymm2, %ymm0, %ymm0     /* + y[i..i+3]     */
        vaddpd          %ymm3, %ymm1, %ymm1     /* + y[i+4..i+7]   */

        vmovupd         %ymm0, 0(%rdx,%r8,8)
        vmovupd         %ymm1, 32(%rdx,%r8,8)

        addq            $8, %r8
        decq            %r9
        jnz             .Lloop8

        /* ---- remainder handling ---- */
.Lrest:
        movq            %rdi, %r9
        subq            %r8, %r9                /* r9 = n - i (>= 0) */
        jz              .Ldone

        /* 4 elements */
        cmpq            $4, %r9
        jb              .Ltail2
        vmovupd         0(%rsi,%r8,8), %ymm0
        vmovupd         0(%rdx,%r8,8), %ymm1
        vmulpd          %ymm7, %ymm0, %ymm0
        vaddpd          %ymm1, %ymm0, %ymm0
        vmovupd         %ymm0, 0(%rdx,%r8,8)
        addq            $4, %r8
        subq            $4, %r9

        /* 2 elements */
.Ltail2:
        cmpq            $2, %r9
        jb              .Ltail1
        vmovupd         0(%rsi,%r8,8), %xmm0
        vmovupd         0(%rdx,%r8,8), %xmm1
        vmulpd          %xmm7, %xmm0, %xmm0
        vaddpd          %xmm1, %xmm0, %xmm0
        vmovupd         %xmm0, 0(%rdx,%r8,8)
        addq            $2, %r8
        subq            $2, %r9

        /* 1 element */
.Ltail1:
        testq           %r9, %r9
        jz              .Ldone
        vmovsd          0(%rsi,%r8,8), %xmm0
        vmulsd          %xmm7, %xmm0, %xmm0
        vaddsd          0(%rdx,%r8,8), %xmm0, %xmm0
        vmovsd          %xmm0, 0(%rdx,%r8,8)

.Ldone:
        vzeroupper                              /* avoid AVX->SSE transition penalty in caller */
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
