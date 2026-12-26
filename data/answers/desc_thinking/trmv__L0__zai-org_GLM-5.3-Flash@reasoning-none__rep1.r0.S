/* call-id: 093930 */
/*
 * trmv.S -- void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes, for a lower-triangular row-major n x n matrix L:
 *
 *     for (i = 0; i < n; i++) {
 *         y[i] = 0.0;
 *         for (j = 0; j <= i; j++)
 *             y[i] += L[i*n + j] * x[j];
 *     }
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Vectorized with AVX 256-bit ops; the (up to 3-element) tail of each row is
 * done with VEX-encoded SSE2 scalar ops (vmovsd/vmulsd/vaddsd). No FMA and
 * no AVX-512 is used. No calls, no stack frame, no callee-saved registers.
 *
 * Entry:  rdi = n   rsi = L   rdx = x   rcx = y
 *
 * Register map:
 *   rdi = n (preserved, used for row stride)     rsi = &L[i][0] (row pointer)
 *   rdx = x (preserved)                          rcx = &y[i]
 *   r9  = rows remaining        r10 = len = i+1  rax = q = len/4 (vector count)
 *   r8  = t = len%4 (tail count) r11 = byte offset within current row
 *
 * Only elements with j <= i are ever loaded, so the arbitrary values above
 * the diagonal are never touched and no out-of-bounds access can occur.
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        movq    %rdi, %r9               /* rows remaining = n            */
        movq    $1, %r10                /* len = i + 1, starting at i = 0 */
        testq   %r9, %r9
        jz      .Ldone                  /* defensive; n >= 1 per contract */

.Lrow:                                  /* ---------------- one row ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0 = 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1 = 0 */
        xorq    %r11, %r11              /* byte offset within current row = 0 */

        movq    %r10, %rax
        shrq    $2, %rax                /* rax = q = len / 4 (full vectors) */
        movq    %r10, %r8
        andq    $3, %r8                 /* r8  = t = len % 4 (scalar tail)  */

        testq   %rax, %rax
        jz      .Ltail                  /* fewer than 4 elements: tail only */

        testb   $1, %al                 /* q odd?                    */
        jz      .Lpair
        /* odd q: process the first vector alone */
        vmovupd (%rsi,%r11), %ymm2      /* L[i][0..3]  */
        vmovupd (%rdx,%r11), %ymm3      /* x[0..3]     */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r11
        decq    %rax
        jz      .Lhoriz

.Lpair:                                 /* main loop: two vectors per pass */
        vmovupd (%rsi,%r11), %ymm2      /* L[i][4k..4k+3]   */
        vmovupd (%rdx,%r11), %ymm3      /* x[4k..4k+3]      */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rsi,%r11), %ymm4    /* L[i][4k+4..4k+7] */
        vmovupd 32(%rdx,%r11), %ymm5    /* x[4k+4..4k+7]    */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        addq    $64, %r11
        subq    $2, %rax
        jnz     .Lpair

.Lhoriz:                                /* total = hsum(acc0 + acc1) */
        vaddpd         %ymm1, %ymm0, %ymm0
        vextractf128   $1, %ymm0, %xmm1
        vaddpd         %xmm1, %xmm0, %xmm0
        vhaddpd        %xmm0, %xmm0, %xmm0   /* both lanes = full sum */

.Ltail:                                 /* remaining t (0..3) scalar products */
        testq   %r8, %r8
        jz      .Lstore
.Ltail_loop:
        vmovsd  (%rsi,%r11), %xmm2      /* L[i][j] with j <= i */
        vmovsd  (%rdx,%r11), %xmm3      /* x[j]                */
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %r11
        decq    %r8
        jnz     .Ltail_loop

.Lstore:
        vmovsd  %xmm0, (%rcx)           /* y[i] = result */

        addq    $8, %rcx                /* &y[i+1]                     */
        leaq    (%rsi,%rdi,8), %rsi     /* row pointer L += n (next row) */
        incq    %r10                    /* len = i + 2                 */
        decq    %r9
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
