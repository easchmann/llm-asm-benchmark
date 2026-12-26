/*
 * atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * System V AMD64:  rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp
 *
 * A is stored row-major (m x n), x and y have n doubles, tmp has m doubles.
 * y is zeroed first (it is write-only), tmp is scratch space.
 *
 * Register plan:
 *   rdx  - pointer to the current row of A (advances by 8*n per row)
 *   r9   - pointer to the current element of tmp (advances by 8 per row)
 *   rdi  - number of rows still to process
 *   rsi  - n (constant)
 *   rcx  - x (constant base pointer)
 *   r8   - y (constant base pointer)
 *   r11  - n & ~3  (first column past the full 4-wide vector part)
 *   rax  - r11 & ~7 (first column past the full 8-wide unrolled part)
 *   r10  - column index j
 *
 * Only caller-saved registers are used, so no stack frame / no saves.
 * Vector width: 256 bits = 4 doubles, AVX only (no FMA, no AVX-512).
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        movq    %rsi, %r11
        andq    $-4, %r11               /* r11 = n & ~3                 */

        vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = +0.0                  */

        /* ---------------- y[j] = 0.0 for all j ---------------- */
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jae     .Lclr_scalar
.Lclr_vec:
        vmovupd %ymm0, (%r8,%r10,8)     /* y[j..j+3] = 0                */
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lclr_vec
.Lclr_scalar:
        cmpq    %rsi, %r10
        jae     .Lclr_done
.Lclr_s_loop:
        vmovsd  %xmm0, (%r8,%r10,8)
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Lclr_s_loop
.Lclr_done:

        testq   %rdi, %rdi
        jle     .Lepilog                /* m >= 1 is guaranteed, cheap  */
                                        /* guard keeps it robust        */
        /* ---------------- row loop ---------------- */
.Lrow:
        /* ---- tmp[i] = sum_j A[i][j] * x[j] ---- */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1 (groups 0,2,..)*/
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator 2 (groups 1,3,..)*/
        xorq    %r10, %r10

        movq    %r11, %rax
        andq    $-8, %rax               /* 8-wide unrolled limit        */
        cmpq    %rax, %r10
        jae     .Ldot_vec4_test
.Ldot_vec8:
        vmovupd (%rdx,%r10,8), %ymm3    /* A[i][j..j+3]                 */
        vmovupd (%rcx,%r10,8), %ymm4    /* x[j..j+3]                    */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd 8(%rdx,%r10,8), %ymm3   /* A[i][j+4..j+7]               */
        vmovupd 8(%rcx,%r10,8), %ymm4   /* x[j+4..j+7]                  */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $8, %r10
        cmpq    %rax, %r10
        jb      .Ldot_vec8
.Ldot_vec4_test:
        cmpq    %r11, %r10
        jae     .Ldot_reduce
        vmovupd (%rdx,%r10,8), %ymm3
        vmovupd (%rcx,%r10,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %r10
.Ldot_reduce:
        vaddpd  %ymm2, %ymm1, %ymm1     /* lane-wise total              */
        vextractf128 $1, %ymm1, %xmm3   /* high 128 -> xmm3             */
        vaddpd  %xmm3, %xmm1, %xmm1     /* [0+2, 1+3]                   */
        vunpckhpd %xmm1, %xmm1, %xmm3   /* xmm3[0] = xmm1[1]            */
        vaddsd  %xmm3, %xmm1, %xmm1     /* full 4-lane sum in xmm1[0]   */
        cmpq    %rsi, %r10
        jae     .Ldot_done
.Ldot_s:                                /* scalar tail: j = n%4 columns */
        vmovsd  (%rdx,%r10,8), %xmm3
        vmulsd  (%rcx,%r10,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Ldot_s
.Ldot_done:
        vmovsd  %xmm1, (%r9)             /* tmp[i] = s                   */

        /* ---- y[j] += A[i][j] * tmp[i] for all j ---- */
        vbroadcastsd (%r9), %ymm5        /* ymm5 = s in all 4 lanes      */
        xorq    %r10, %r10
        cmpq    %rax, %r10
        jae     .Ly_vec4_test
.Ly_vec8:
        vmovupd (%rdx,%r10,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd 8(%rdx,%r10,8), %ymm4
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  (%r8,%r10,8), %ymm3, %ymm3
        vaddpd  8(%r8,%r10,8), %ymm4, %ymm4
        vmovupd %ymm3, (%r8,%r10,8)
        vmovupd %ymm4, 8(%r8,%r10,8)
        addq    $8, %r10
        cmpq    %rax, %r10
        jb      .Ly_vec8
.Ly_vec4_test:
        cmpq    %r11, %r10
        jae     .Ly_s_test
        vmovupd (%rdx,%r10,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  (%r8,%r10,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%r10,8)
        addq    $4, %r10
.Ly_s_test:
        cmpq    %rsi, %r10
        jae     .Lrow_next
.Ly_s:
        vmovsd  (%rdx,%r10,8), %xmm3
        vmulsd  %xmm5, %xmm3, %xmm3
        vaddsd  (%r8,%r10,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%r10,8)
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Ly_s
.Lrow_next:
        leaq    (%rdx,%rsi,8), %rdx      /* A += n (next row)            */
        addq    $8, %r9                  /* tmp++                        */
        decq    %rdi
        jg      .Lrow

.Lepilog:
        vzeroupper
        ret
        .size   atax, .-atax
