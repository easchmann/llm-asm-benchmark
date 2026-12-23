/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * Lower-triangular matrix–vector product, L stored row-major (n x n),
 * only j <= i of row i is used.  y[i] = sum_{j=0..i} L[i*n+j] * x[j].
 *
 * System V AMD64, leaf function, no calls, no stack usage, no callee-saved
 * registers touched (only volatile registers are used).
 *
 * Register map inside the outer loop:
 *   rdi  rows_left (starts at n)
 *   rsi  pL    -> address of L[i][0]  (advances by 8*n bytes per row)
 *   rdx  x     -> base of x, never modified
 *   rcx  py    -> address of y[i]     (advances by 8 bytes per row)
 *   r8   row stride of L in bytes (8*n), computed once
 *   r9   len   = i+1 = number of doubles of the row that are inside the triangle
 *   r10  pL walk (j-th element of the current row of L)
 *   r11  x  walk (x[j])
 *   rax  inner loop counters
 *
 * ymm0..ymm3  four AVX2 accumulators (4 doubles each)
 * ymm4,ymm5   loads of L / x, ymm6 product chunk
 * xmm7        scalar tail sum
 *
 * All memory forms are unaligned; only j <= i is ever loaded, so the arbitrary
 * values above the diagonal in L are never read and nothing out of bounds is
 * touched.  No AVX-512, no FMA, no FP settings are changed.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        .cfi_startproc

        testq   %rdi, %rdi              /* robustness: empty matrix does nothing */
        jle     .Ldone

        leaq    (,%rdi,8), %r8          /* r8 = 8*n  (row stride in bytes) */
        movq    $1, %r9                 /* len = i+1 = 1 for row 0 */

        .p2align 4
.Lrow:                                  /* ---- row i, len = r9 ---- */
        vpxor   %ymm0, %ymm0, %ymm0     /* clear accumulators for this row */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm7, %xmm7, %xmm7

        movq    %rsi, %r10              /* pL walk  = &L[i][0] */
        movq    %rdx, %r11              /* x  walk  = &x[0]    */

        /* ---- stage A: 16 doubles per iteration, 4 unrolled chunks ---- */
        movq    %r9, %rax
        shrq    $4, %rax                /* cnt16 = len >> 4 */
        jz      .Lb_entry
        .p2align 4
.La:
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0

        vmovupd 32(%r10), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd 64(%r10), %ymm4
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%r10), %ymm4
        vmovupd 96(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $128, %r10
        addq    $128, %r11
        decq    %rax
        jnz     .La

        /* ---- stage B: 4 doubles per iteration, 0..3 iterations ---- */
.Lb_entry:
        movq    %r9, %rax
        shrq    $2, %rax
        andq    $3, %rax                /* cnt4 = (len >> 2) & 3 */
        jz      .Lc_entry
.Lb:
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Lb

        /* ---- stage C: scalar tail, 0..3 elements ---- */
.Lc_entry:
        movq    %r9, %rax
        andq    $3, %rax                /* cnt1 = len & 3 */
        jz      .Lred
        .p2align 4
.Lc:
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lc

        /* ---- horizontal reduction and store y[i] ---- */
.Lred:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [a0+a1, a2+a3, -, -] */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* low lane = sum of 4 lanes */
        vaddsd  %xmm7, %xmm0, %xmm0     /* plus scalar tail */
        vmovsd  %xmm0, (%rcx)           /* y[i] = ... */

        /* ---- next row ---- */
        addq    %r8, %rsi               /* pL += 8*n  -> row i+1 */
        addq    $8, %rcx                /* py += 8    -> y[i+1]  */
        incq    %r9                     /* len = i+2 */
        decq    %rdi                    /* rows_left-- */
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
        .cfi_endproc
        .size   trmv, .-trmv
