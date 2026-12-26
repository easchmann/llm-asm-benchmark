/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix stored row-major: A[i][j] = A[i*m + j].
 *   s[j] = sum_i A[i][j] * r[i]      (A^T * r)
 *   q[i] = sum_j A[i][j] * p[j]      (A   * p)
 *
 * System V AMD64: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *                 16(%rsp) = r
 *
 * Single streaming pass over A:
 *   - for every row i: build q[i] from vector accumulators while
 *     simultaneously performing s[j] += A[i][j]*r[i] with vector stores
 *     (s is small and stays hot in L1).
 * Only SSE2/AVX/AVX2 (no FMA, no AVX-512).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    16(%rsp), %r10              /* %r10 = r                */

        /* ---------------------------------------------------------- */
        /* zero s[0 .. m-1]                                            */
        /* ---------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax                  /* index                   */
        movq    %rdi, %r11
        shrq    $2, %r11                    /* m / 4                   */
        testq   %r11, %r11
        je      .Lz_tail
.Lz4:
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        decq    %r11
        jne     .Lz4
.Lz_tail:
        cmpq    %rdi, %rax
        jge     .Lrow
        movq    $0, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lz_tail

        .p2align 4
        /* ---------------------------------------------------------- */
        /* row loop                                                    */
        /*   %rdx  = current row of A                                  */
        /*   %rsi  = remaining rows (n)                                */
        /*   %r8   = q pointer                                         */
        /*   %r10  = r pointer                                         */
        /*   %rax  = column index j inside the row                     */
        /*   %ymm15 = broadcast of r[i]                                */
        /*   %ymm8..%ymm11 = q accumulators, %xmm12 = scalar tail acc  */
        /* ---------------------------------------------------------- */
.Lrow:
        testq   %rsi, %rsi
        jle     .Ldone

        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %xmm12, %xmm12, %xmm12
        vbroadcastsd (%r10), %ymm15         /* r[i]                    */
        xorl    %eax, %eax                  /* j = 0                   */

        leaq    -16(%rdi), %r11
        cmpq    %r11, %rax
        jg      .Lv4_check

        .p2align 4
        /* ---------------- 16 columns per iteration ----------------- */
.Lv16:
        vmovupd  0(%rdx,%rax,8), %ymm0
        vmovupd 32(%rdx,%rax,8), %ymm1
        vmovupd 64(%rdx,%rax,8), %ymm2
        vmovupd 96(%rdx,%rax,8), %ymm3

        vmovupd  0(%r9,%rax,8), %ymm4
        vmovupd 32(%r9,%rax,8), %ymm5
        vmovupd 64(%r9,%rax,8), %ymm6
        vmovupd 96(%r9,%rax,8), %ymm7

        vmulpd  %ymm4,  %ymm0, %ymm4        /* A * p                   */
        vaddpd  %ymm8,  %ymm4, %ymm8
        vmulpd  %ymm5,  %ymm1, %ymm5
        vaddpd  %ymm9,  %ymm5, %ymm9
        vmulpd  %ymm6,  %ymm2, %ymm6
        vaddpd %ymm10,  %ymm6, %ymm10
        vmulpd  %ymm7,  %ymm3, %ymm7
        vaddpd %ymm11,  %ymm7, %ymm11

        vmovupd  0(%rcx,%rax,8), %ymm4      /* s (old)                 */
        vmovupd 32(%rcx,%rax,8), %ymm5
        vmovupd 64(%rcx,%rax,8), %ymm6
        vmovupd 96(%rcx,%rax,8), %ymm7

        vmulpd %ymm15, %ymm0, %ymm0         /* A * r[i]                */
        vmulpd %ymm15, %ymm1, %ymm1
        vmulpd %ymm15, %ymm2, %ymm2
        vmulpd %ymm15, %ymm3, %ymm3

        vaddpd  %ymm4, %ymm0, %ymm4
        vaddpd  %ymm5, %ymm1, %ymm5
        vaddpd  %ymm6, %ymm2, %ymm6
        vaddpd  %ymm7, %ymm3, %ymm7

        vmovupd %ymm4,  0(%rcx,%rax,8)      /* s = s + A*r[i]          */
        vmovupd %ymm5, 32(%rcx,%rax,8)
        vmovupd %ymm6, 64(%rcx,%rax,8)
        vmovupd %ymm7, 96(%rcx,%rax,8)

        addq    $16, %rax
        cmpq    %r11, %rax
        jle     .Lv16

        /* ---------------- 4 columns per iteration ------------------ */
.Lv4_check:
        leaq    -4(%rdi), %r11
        cmpq    %r11, %rax
        jg      .Lv1_check
.Lv4:
        vmovupd 0(%rdx,%rax,8), %ymm0
        vmovupd 0(%r9,%rax,8), %ymm1
        vmovupd 0(%rcx,%rax,8), %ymm2

        vmulpd  %ymm1, %ymm0, %ymm3          /* A * p                   */
        vaddpd  %ymm8, %ymm3, %ymm8

        vmulpd %ymm15, %ymm0, %ymm0          /* A * r[i]                */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, 0(%rcx,%rax,8)

        addq    $4, %rax
        cmpq    %r11, %rax
        jle     .Lv4

        /* ---------------- scalar tail (< 4 columns) --------------- */
.Lv1_check:
        cmpq    %rdi, %rax
        jge     .Lrow_end
.Lv1:
        vmovsd  0(%rdx,%rax,8), %xmm0        /* a                       */
        vmovsd  0(%r9,%rax,8), %xmm1         /* p[j]                    */
        vmovsd  0(%rcx,%rax,8), %xmm2        /* s[j] (old)              */

        vmulsd  %xmm1, %xmm0, %xmm1          /* a*p                     */
        vaddsd %xmm12, %xmm1, %xmm12

        vmulsd %xmm15, %xmm0, %xmm0          /* a*r[i]                  */
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rcx,%rax,8)

        addq    $1, %rax
        cmpq    %rdi, %rax
        jl      .Lv1

        /* ---------------- reduce q[i] ----------------------------- */
.Lrow_end:
        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd %ymm11, %ymm10, %ymm10
        vaddpd %ymm10, %ymm8, %ymm8

        vextractf128 $1, %ymm8, %xmm10
        vaddpd  %xmm10, %xmm8, %xmm8
        vpermilpd $1, %xmm8, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8
        vaddsd %xmm12, %xmm8, %xmm8
        vmovsd  %xmm8, (%r8)                 /* q[i]                    */

        leaq    (%rdx,%rdi,8), %rdx          /* next row: + m*8 bytes   */
        addq    $8, %r8
        addq    $8, %r10
        subq    $1, %rsi
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
