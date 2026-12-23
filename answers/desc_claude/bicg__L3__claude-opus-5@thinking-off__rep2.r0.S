/* bicg: s = A^T * r, q = A * p
 *
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r)
 *
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 16(%rbp) = r
 *
 * A is n x m, row-major: A[i*m + j]
 * s, p have m elements;  q, r have n elements.
 *
 *   s[j] = sum_i A[i*m+j] * r[i]
 *   q[i] = sum_j A[i*m+j] * p[j]
 *
 * Single fused pass over A: for each row i, accumulate q[i] and
 * update s[] in place.  Uses only AVX (no FMA, no AVX-512).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %r12
        pushq   %r13

        movq    16(%rbp), %r10          /* r pointer (7th arg, on stack) */

        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

/* ---------------- zero s[0..m-1] ---------------- */
        xorq    %rax, %rax
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rdi, %r11
        andq    $-4, %r11               /* m & ~3 */
        je      .Lzs_tail
.Lzs_loop:
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lzs_loop
.Lzs_tail:
        cmpq    %rdi, %rax
        jae     .Lzs_done
.Lzs_tail_loop:
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lzs_tail_loop
.Lzs_done:

        movq    %rdi, %r11
        andq    $-4, %r11               /* m4 = m rounded down to mult of 4 */
        movq    %rdi, %r13
        andq    $-8, %r13               /* m8 = m rounded down to mult of 8 */

        xorq    %r12, %r12              /* i = 0 */

/* ================= row loop ================= */
.Lrow:
        vbroadcastsd (%r10,%r12,8), %ymm3   /* ymm3 = r[i] broadcast */

        vxorpd  %xmm4, %xmm4, %xmm4     /* q[i] accumulator 0 */
        vxorpd  %xmm5, %xmm5, %xmm5     /* q[i] accumulator 1 */

        xorq    %rax, %rax              /* j = 0 */

        cmpq    %r13, %rax
        jae     .Lj4
.Lj8:
        vmovupd (%rdx,%rax,8), %ymm0        /* a0 = A[i][j   .. j+3] */
        vmovupd 32(%rdx,%rax,8), %ymm1      /* a1 = A[i][j+4 .. j+7] */

        /* q accumulation: acc += a * p */
        vmulpd  (%r9,%rax,8), %ymm0, %ymm6
        vmulpd  32(%r9,%rax,8), %ymm1, %ymm7
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm5, %ymm5

        /* s update: s[j..] += a * r[i] */
        vmulpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
        vaddpd  32(%rcx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm0, (%rcx,%rax,8)
        vmovupd %ymm1, 32(%rcx,%rax,8)

        addq    $8, %rax
        cmpq    %r13, %rax
        jb      .Lj8

.Lj4:
        cmpq    %r11, %rax
        jae     .Ljreduce
.Lj4_loop:
        vmovupd (%rdx,%rax,8), %ymm0
        vmulpd  (%r9,%rax,8), %ymm0, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lj4_loop

.Ljreduce:
        /* horizontal sum of ymm4 + ymm5 into xmm2 (scalar) */
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm2
        vaddpd  %xmm2, %xmm4, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2

        /* scalar remainder: j = m4 .. m-1 */
        cmpq    %rdi, %rax
        jae     .Lrow_store
.Ltail_loop:
        vmovsd  (%rdx,%rax,8), %xmm0        /* a = A[i][j] */
        vmulsd  (%r9,%rax,8), %xmm0, %xmm1  /* a * p[j] */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm3, %xmm0, %xmm0         /* a * r[i] */
        vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ltail_loop

.Lrow_store:
        vmovsd  %xmm2, (%r8,%r12,8)         /* q[i] = accumulator */

        leaq    (%rdx,%rdi,8), %rdx         /* advance A by one row */
        incq    %r12
        cmpq    %rsi, %r12
        jb      .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
