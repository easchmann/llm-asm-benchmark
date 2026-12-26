/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * x86-64, System V AMD64, GNU assembler, AT&T syntax.
 * SSE2 / AVX / AVX2 only (no AVX-512, no function calls, no stack frame).
 *
 * Args:  rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp
 *
 * Algorithm:
 *   for j in 0..n-1: y[j] = 0
 *   for i in 0..m-1:
 *       t     = sum_j A[i*n+j] * x[j]
 *       tmp[i] = t
 *       for j in 0..n-1: y[j] += A[i*n+j] * t
 *
 * All inner loops walk contiguous blocks of n doubles with byte stride 8.
 * Chunking of an inner loop of length n: 8-wide (2x256) loop, then at most one
 * 4-wide (256-bit), one 2-wide (128-bit) and one scalar chunk.  Since the
 * remainders after the 8-wide loop are 0..7, each of those three is executed at
 * most once, and every memory access stays strictly inside its array.
 * Vector accesses use the unaligned forms because rows may start anywhere.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        /* ---------- Phase 0: zero y[0 .. n-1] ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0             /* zero vector */
        movq    %r8, %r10                       /* y pointer */
        movq    %rsi, %r11                      /* count = n */
        cmpq    $8, %r11
        jb      .Laz4
.Laz8:
        vmovupd %ymm0, (%r10)
        vmovupd %ymm0, 32(%r10)
        addq    $64, %r10
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Laz8
.Laz4:
        cmpq    $4, %r11
        jb      .Laz2
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        subq    $4, %r11
.Laz2:
        cmpq    $2, %r11
        jb      .Laz1
        vmovupd %xmm0, (%r10)                   /* 2 doubles */
        addq    $16, %r10
        subq    $2, %r11
.Laz1:
        testq   %r11, %r11
        jz      .Lazdone
        vmovsd  %xmm0, (%r10)                   /* 1 double */
.Lazdone:

        /* ---------- outer loop over the m rows of A ---------- */
        testq   %rdi, %rdi                      /* rows still to do */
        jz      .Ldone
        .p2align 4
.Lrow:
        /* ===== dot: t = sum_j A[i][j]*x[j] ===== */
        movq    %rdx, %rax                      /* pA = row base */
        movq    %rcx, %r10                      /* xp = x base  */
        movq    %rsi, %r11                      /* count = n    */
        vxorpd  %ymm4, %ymm4, %ymm4             /* accum chain 1 (4 lanes) */
        vxorpd  %ymm5, %ymm5, %ymm5             /* accum chain 2 (4 lanes) */
        vxorpd  %xmm7, %xmm7, %xmm7             /* 2-lane tail accumulator */
        vxorpd  %xmm8, %xmm8, %xmm8             /* scalar tail accumulator */
        cmpq    $8, %r11
        jb      .Ld4
        .p2align 4
.Ld8:
        vmovupd (%rax), %ymm0                   /* A row: j, j+1, j+2, j+3 */
        vmovupd 32(%rax), %ymm1                 /* A row: j+4 .. j+7      */
        vmovupd (%r10), %ymm2                   /* x:       j .. j+3      */
        vmovupd 32(%r10), %ymm3                 /* x:       j+4 .. j+7   */
        vmulpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        addq    $64, %rax
        addq    $64, %r10
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Ld8
.Ld4:
        cmpq    $4, %r11
        jb      .Ld2
        vmovupd (%rax), %ymm0
        vmovupd (%r10), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %r11
.Ld2:
        cmpq    $2, %r11
        jb      .Ld1
        vmovupd (%rax), %xmm0
        vmovupd (%r10), %xmm2
        vmulpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm0, %xmm7, %xmm7
        addq    $16, %rax
        addq    $16, %r10
        subq    $2, %r11
.Ld1:
        cmpq    $1, %r11
        jb      .Ldred
        vmovsd  (%rax), %xmm0
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm8, %xmm8

        /* ---- horizontal reduction to the scalar t ---- */
.Ldred:
        vaddpd  %ymm5, %ymm4, %ymm4             /* join the two chains */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4             /* [s0+s2, s1+s3] */
        vshufpd $1, %xmm4, %xmm4, %xmm5         /* [s1+s3, s0+s2] */
        vaddsd  %xmm5, %xmm4, %xmm4             /* low = sum of 4 lanes */
        vshufpd $1, %xmm7, %xmm7, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7             /* low = 2-lane tail sum */
        vaddsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm8, %xmm4, %xmm4             /* + scalar tail         */

        vmovsd  %xmm4, (%r9)                    /* tmp[i] = t */
        vbroadcastsd (%r9), %ymm6               /* ymm6 = [t,t,t,t] */
        vmovddup %xmm4, %xmm7                   /* xmm7 = [t,t]     */

        /* ===== AXPY: y[j] += A[i][j]*t ===== */
        movq    %rdx, %rax                      /* pA = row base */
        movq    %r8, %r10                       /* yp = y base   */
        movq    %rsi, %r11                      /* count = n     */
        cmpq    $8, %r11
        jb      .La4
        .p2align 4
.La8:
        vmovupd (%rax), %ymm0
        vmovupd 32(%rax), %ymm1
        vmovupd (%r10), %ymm2
        vmovupd 32(%r10), %ymm3
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm2
        vmovupd %ymm2, (%r10)
        vmulpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm3
        vmovupd %ymm3, 32(%r10)
        addq    $64, %rax
        addq    $64, %r10
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .La8
.La4:
        cmpq    $4, %r11
        jb      .La2
        vmovupd (%rax), %ymm0
        vmovupd (%r10), %ymm2
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm2
        vmovupd %ymm2, (%r10)
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %r11
.La2:
        cmpq    $2, %r11
        jb      .La1
        vmovupd (%rax), %xmm0
        vmovupd (%r10), %xmm2
        vmulpd  %xmm7, %xmm0, %xmm0
        vaddpd  %xmm2, %xmm0, %xmm2
        vmovupd %xmm2, (%r10)
        addq    $16, %rax
        addq    $16, %r10
        subq    $2, %r11
.La1:
        cmpq    $1, %r11
        jb      .Lnext
        vmovsd  (%rax), %xmm0
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm4, %xmm0, %xmm0             /* t still in xmm4 low */
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)

        /* ---- next row: pA += 8*n, &tmp[i] += 8, one row left ---- */
.Lnext:
        leaq    (%rdx,%rsi,8), %rdx
        addq    $8, %r9
        subq    $1, %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
