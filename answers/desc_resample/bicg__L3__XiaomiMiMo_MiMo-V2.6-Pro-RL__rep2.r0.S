/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *   A : n x m, row-major, element (i,j) = A[i*m + j]   (i = row, j = column)
 *   s : length m (output)   s[j] = sum_i A[i*m + j] * r[i]
 *   q : length n (output)   q[i] = sum_j A[i*m + j] * p[j]
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * Register usage inside:
 *   rbx = m                     rsi = rows still to process
 *   rdx = pointer to current row of A
 *   rcx = s (base)              r8  = pointer to current q[i]
 *   r9  = p (base)              r12 = pointer to current r[i]
 *   r10 = column index j        r11 = scratch
 *   ymm8        = broadcast of r[i]
 *   ymm0, ymm1  = partial dot products for q[i] (4 lanes each)
 *   ymm9 (low)  = scalar partial dot product for q[i]
 *   ymm2,3,4,5,6,7,10,11 = work registers
 *
 * Only AVX/AVX2 (and classic SSE2) instructions are used.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12

        movq    24(%rsp), %r12          /* r  (7th argument) */
        movq    %rdi, %rbx              /* m */

        /* ------------- s = 0 (m is a run-time value) ------------- */
        xorl    %r10d, %r10d            /* j = 0 */
        movq    %rbx, %r11
        andq    $-8, %r11               /* m & ~7 */
        vxorpd  %ymm2, %ymm2, %ymm2
        testq   %r11, %r11
        je      .Lzero_tail
        .p2align 4
.Lzero_vec:
        vmovupd %ymm2, (%rcx,%r10,8)
        vmovupd %ymm2, 32(%rcx,%r10,8)
        addq    $8, %r10
        cmpq    %r10, %r11
        ja      .Lzero_vec
.Lzero_tail:
        cmpq    %r10, %rbx
        jbe     .Lzero_done
.Lzero_st:
        movq    $0, (%rcx,%r10,8)       /* +0.0 */
        addq    $1, %r10
        cmpq    %r10, %rbx
        ja      .Lzero_st
.Lzero_done:

        /* ------------- main loop over rows i = 0 .. n-1 ------------- */
        .p2align 4
.Lrow:
        vbroadcastsd (%r12), %ymm8      /* r[i] in all 4 lanes */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm9, %ymm9, %ymm9

        xorl    %r10d, %r10d            /* j = 0 */
        movq    %rbx, %r11
        andq    $-8, %r11               /* m & ~7 */
        cmpq    %r10, %r11
        jbe     .Lblock4

        .p2align 4
.Lbig8:
        vmovupd (%rdx,%r10,8), %ymm4        /* A[i][j .. j+3] */
        vmovupd 32(%rdx,%r10,8), %ymm5      /* A[i][j+4 .. j+7] */
        vmovupd (%r9,%r10,8), %ymm6         /* p[j .. j+3] */
        vmovupd 32(%r9,%r10,8), %ymm7       /* p[j+4 .. j+7] */

        /* q[i] += A * p  (accumulate in ymm0 / ymm1) */
        vmulpd  %ymm6, %ymm4, %ymm10
        vmulpd  %ymm7, %ymm5, %ymm11
        vaddpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm11, %ymm1, %ymm1

        /* s[j..j+7] += A * r[i] */
        vmulpd  %ymm8, %ymm4, %ymm10
        vmulpd  %ymm8, %ymm5, %ymm11
        vmovupd (%rcx,%r10,8), %ymm2
        vmovupd 32(%rcx,%r10,8), %ymm3
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3
        vmovupd %ymm2, (%rcx,%r10,8)
        vmovupd %ymm3, 32(%rcx,%r10,8)

        addq    $8, %r10
        cmpq    %r10, %r11
        ja      .Lbig8

        /* one extra 4-wide block if (m & 7) >= 4 */
        .p2align 4
.Lblock4:
        movq    %rbx, %r11
        andq    $-4, %r11               /* m & ~3 */
        cmpq    %r10, %r11
        jbe     .Lscalar

        .p2align 4
.Lone4:
        vmovupd (%rdx,%r10,8), %ymm4
        vmovupd (%r9,%r10,8), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm10
        vaddpd  %ymm10, %ymm0, %ymm0
        vmulpd  %ymm8, %ymm4, %ymm10
        vmovupd (%rcx,%r10,8), %ymm2
        vaddpd  %ymm10, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%r10,8)
        addq    $4, %r10
        cmpq    %r10, %r11
        ja      .Lone4

        /* up to 3 remaining columns, scalar (never touches ymm0/1/8) */
        .p2align 4
.Lscalar:
        cmpq    %r10, %rbx
        jbe     .Lreduce
.Lsc:
        vmovsd  (%rdx,%r10,8), %xmm4
        vmovsd  (%r9,%r10,8), %xmm6
        vmulsd  %xmm6, %xmm4, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm8, %xmm4, %xmm10
        vmovsd  (%rcx,%r10,8), %xmm2
        vaddsd  %xmm10, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%r10,8)
        addq    $1, %r10
        cmpq    %r10, %rbx
        ja      .Lsc

        /* q[i] = horizontal sum (ymm0 + ymm1 + scalar partial) */
.Lreduce:
        vaddpd   %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [c,d] */
        vaddpd   %xmm1, %xmm0, %xmm0    /* [a+c, b+d] */
        vmovhlps %xmm0, %xmm0, %xmm1    /* xmm1 low = b+d */
        vaddsd   %xmm1, %xmm0, %xmm0
        vaddsd   %xmm9, %xmm0, %xmm0
        vmovsd   %xmm0, (%r8)           /* q[i] */

        addq    $8, %r8                 /* next q[i] */
        addq    $8, %r12                /* next r[i] */
        leaq    (%rdx,%rbx,8), %rdx     /* A += m rows stride */
        decq    %rsi
        jnz     .Lrow

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg
