/* ---------------------------------------------------------------------------
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *   A is an n x m matrix stored row-major: element (i, j) == A[i*m + j]
 *   s, p : length m
 *   q, r : length n
 *   s and q are outputs (their incoming contents are undefined)
 *
 * Algorithm (identical work as the reference, vectorised):
 *   s[0..m-1] = 0
 *   for each row i:
 *       r_i            = r[i]
 *       for j = 0 .. m-1:
 *           s[j] += r_i * A[i][j]
 *           q[i] += A[i][j] * p[j]
 *
 * Uses SSE2/AVX/AVX2 only.  No calls are made.
 *
 * Register usage inside the row loop:
 *   rdi  = m (constant)        rsi  = remaining rows (n)
 *   rdx  = running pointer into the row of A (auto-advances by 8*m per row)
 *   rcx  = s base (constant)   r9   = p base (constant)
 *   r8   = running q pointer   rbx  = running r pointer
 *   r10  = running s pointer   r11  = running p pointer
 *   ymm15= broadcast of r[i]
 *   ymm8..ymm11 = four partial dot-product accumulators
 *   ymm13 = accumulator for the scalar tail of the dot product
 * ------------------------------------------------------------------------- */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        movq    16(%rsp), %rbx           /* rbx = r (7th argument on stack) */

        /* ---------------- s[i] = 0.0 , i = 0 .. m-1 ---------------- */
        movq    %rcx, %r10               /* r10 = &s[0]          */
        movq    %rdi, %rax               /* rax = m              */
        vpxor   %ymm0, %ymm0, %ymm0
        cmpq    $4, %rax
        jb      .Lzero_tail
        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_scalar:
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        decq    %rax
        jnz     .Lzero_scalar
.Lzero_done:

        /* ---------------- row loop ---------------- */
        .p2align 4
.Lrow:
        vbroadcastsd (%rbx), %ymm15      /* r[i] in all four lanes */

        movq    %rcx, %r10               /* &s[0] for this row */
        movq    %r9,  %r11               /* &p[0] for this row */
        movq    %rdi, %rax               /* columns left = m   */

        vpxor   %ymm8,  %ymm8,  %ymm8    /* dot accumulators   */
        vpxor   %ymm9,  %ymm9,  %ymm9
        vpxor   %ymm10, %ymm10, %ymm10
        vpxor   %ymm11, %ymm11, %ymm11
        vpxor   %ymm13, %ymm13, %ymm13   /* scalar tail accumulator */

        cmpq    $16, %rax
        jb      .Lrest8

        /* ==== main loop: 16 doubles (4 x 4) per iteration ==== */
        .p2align 4
.Lloop16:
        /* ---- block 0 : j+0 .. j+3 , accumulates ymm8 ---- */
        vmovupd  0(%rdx), %ymm1          /* A row             */
        vmovupd  0(%r10), %ymm2          /* s                 */
        vmovupd  0(%r11), %ymm3          /* p                 */
        vmulpd   %ymm15, %ymm1, %ymm4    /* r_i * A           */
        vaddpd   %ymm2, %ymm4, %ymm4     /* s + r_i * A       */
        vmovupd  %ymm4, 0(%r10)          /* store s           */
        vmulpd   %ymm1, %ymm3, %ymm5     /* A * p             */
        vaddpd   %ymm8, %ymm5, %ymm8

        /* ---- block 1 : j+4 .. j+7 , accumulates ymm9 ---- */
        vmovupd  32(%rdx), %ymm1
        vmovupd  32(%r10), %ymm2
        vmovupd  32(%r11), %ymm3
        vmulpd   %ymm15, %ymm1, %ymm4
        vaddpd   %ymm2, %ymm4, %ymm4
        vmovupd  %ymm4, 32(%r10)
        vmulpd   %ymm1, %ymm3, %ymm5
        vaddpd   %ymm9, %ymm5, %ymm9

        /* ---- block 2 : j+8 .. j+11 , accumulates ymm10 ---- */
        vmovupd  64(%rdx), %ymm1
        vmovupd  64(%r10), %ymm2
        vmovupd  64(%r11), %ymm3
        vmulpd   %ymm15, %ymm1, %ymm4
        vaddpd   %ymm2, %ymm4, %ymm4
        vmovupd  %ymm4, 64(%r10)
        vmulpd   %ymm1, %ymm3, %ymm5
        vaddpd   %ymm10, %ymm5, %ymm10

        /* ---- block 3 : j+12 .. j+15 , accumulates ymm11 ---- */
        vmovupd  96(%rdx), %ymm1
        vmovupd  96(%r10), %ymm2
        vmovupd  96(%r11), %ymm3
        vmulpd   %ymm15, %ymm1, %ymm4
        vaddpd   %ymm2, %ymm4, %ymm4
        vmovupd  %ymm4, 96(%r10)
        vmulpd   %ymm1, %ymm3, %ymm5
        vaddpd   %ymm11, %ymm5, %ymm11

        addq    $128, %rdx
        addq    $128, %r10
        addq    $128, %r11
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lloop16

        /* ==== 8 doubles per iteration ==== */
.Lrest8:
        cmpq    $8, %rax
        jb      .Lrest4
        vmovupd  0(%rdx), %ymm1
        vmovupd  0(%r10), %ymm2
        vmovupd  0(%r11), %ymm3
        vmulpd   %ymm15, %ymm1, %ymm4
        vaddpd   %ymm2, %ymm4, %ymm4
        vmovupd  %ymm4, 0(%r10)
        vmulpd   %ymm1, %ymm3, %ymm5
        vaddpd   %ymm8, %ymm5, %ymm8

        vmovupd  32(%rdx), %ymm1
        vmovupd  32(%r10), %ymm2
        vmovupd  32(%r11), %ymm3
        vmulpd   %ymm15, %ymm1, %ymm4
        vaddpd   %ymm2, %ymm4, %ymm4
        vmovupd  %ymm4, 32(%r10)
        vmulpd   %ymm1, %ymm3, %ymm5
        vaddpd   %ymm9, %ymm5, %ymm9

        addq    $64, %rdx
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rax
        jmp     .Lrest8

        /* ==== 4 doubles per iteration ==== */
        .p2align 4
.Lrest4:
        cmpq    $4, %rax
        jb      .Ltail
        vmovupd  0(%rdx), %ymm1
        vmovupd  0(%r10), %ymm2
        vmovupd  0(%r11), %ymm3
        vmulpd   %ymm15, %ymm1, %ymm4
        vaddpd   %ymm2, %ymm4, %ymm4
        vmovupd  %ymm4, 0(%r10)
        vmulpd   %ymm1, %ymm3, %ymm5
        vaddpd   %ymm8, %ymm5, %ymm8
        addq    $32, %rdx
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax
        jmp     .Lrest4

        /* ==== scalar tail (m % 4 elements) ==== */
.Ltail:
        testq   %rax, %rax
        jz      .Lreduce
.Ltail_loop:
        vmovsd   0(%rdx), %xmm1
        vmovsd   0(%r10), %xmm2
        vmovsd   0(%r11), %xmm3
        vmulsd   %xmm15, %xmm1, %xmm4    /* r_i * A    */
        vaddsd   %xmm2, %xmm4, %xmm4     /* s + ...    */
        vmovsd   %xmm4, 0(%r10)
        vmulsd   %xmm1, %xmm3, %xmm5     /* A * p      */
        vaddsd   %xmm13, %xmm5, %xmm13   /* dot += ... */
        addq     $8, %rdx
        addq     $8, %r10
        addq     $8, %r11
        decq     %rax
        jnz     .Ltail_loop

        /* ==== finish the row: reduce dot product into q[i] ==== */
.Lreduce:
        vaddpd   %ymm9,  %ymm8,  %ymm8
        vaddpd   %ymm11, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm8,  %ymm8
        vaddpd   %ymm13, %ymm8,  %ymm8   /* add scalar tail sum */
        vextractf128 $1, %ymm8, %xmm9
        vaddpd   %xmm9, %xmm8, %xmm8      /* lane 0/1 = upper+lower */
        vmovhlps %xmm8, %xmm8, %xmm10    /* lane 0 = old lane 1    */
        vaddsd   %xmm10, %xmm8, %xmm8
        vmovsd   %xmm8, (%r8)             /* q[i] = dot             */

        addq    $8, %r8                  /* &q[i+1] */
        addq    $8, %rbx                 /* &r[i+1] */
        decq    %rsi
        jnz     .Lrow

        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
