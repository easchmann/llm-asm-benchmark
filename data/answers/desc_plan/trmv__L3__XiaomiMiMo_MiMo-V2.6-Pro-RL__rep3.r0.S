/* trmv: y = L * x for a lower-triangular (n x n, row-major) matrix L.
 *
 *   void trmv(long n, const double *L, const double *x, double *y);
 *
 * z[i] = sum_{j=0..i} L[i*n + j] * x[j],  stored to y[i].
 *
 * Register map (System V AMD64, all caller-saved; leaf function, no stack):
 *   %rdi  : n                       (never modified; used as scaled index 8*n)
 *   %rsi  : start of current row of L (advances by 8*n bytes per row)
 *   %rdx  : x                       (never modified)
 *   %rcx  : &y[i]                   (advances by 8 bytes per row)
 *   %r8   : rows remaining
 *   %r11  : len = i+1               (elements of row i in the triangle)
 *   %rax  : pL cursor (row), %r9 : pX cursor (x), %r10 : trip count
 *   %ymm0..%ymm3 : four 4-lane dot accumulators, %xmm8 : scalar remainder acc
 *   %ymm4,%ymm5,%xmm9 : temporaries
 */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        movq    %rdi, %r8               /* rows remaining = n (n >= 1) */
        movq    $1, %r11                /* len = i+1 with i = 0 */

        .p2align 4
1:      /* ---- outer loop: one iteration per matrix row i ---- */
        movq    %rsi, %rax              /* pL = &L[i*n]            */
        movq    %rdx, %r9               /* pX = &x[0]              */
        vxorpd  %ymm0, %ymm0, %ymm0     /* clear 4 vector accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8     /* clear scalar remainder accumulator */

        /* ---- inner loop A: blocks of 16 doubles (128 bytes) ---- */
        movq    %r11, %r10
        shrq    $4, %r10                /* q = len >> 4 */
        jz      3f

        .p2align 4
2:
        vmovupd  0(%rax), %ymm4
        vmulpd   0(%r9),  %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm4
        vmulpd  32(%r9),  %ymm4, %ymm4
        vaddpd   %ymm4, %ymm1, %ymm1
        vmovupd 64(%rax), %ymm5
        vmulpd  64(%r9),  %ymm5, %ymm5
        vaddpd   %ymm5, %ymm2, %ymm2
        vmovupd 96(%rax), %ymm5
        vmulpd  96(%r9),  %ymm5, %ymm5
        vaddpd   %ymm5, %ymm3, %ymm3
        addq    $128, %rax
        addq    $128, %r9
        decq    %r10
        jnz     2b

3:      /* ---- inner loop B: blocks of 4 doubles (32 bytes) ---- */
        movq    %r11, %r10
        shrq    $2, %r10
        andq    $3, %r10                /* r = (len >> 2) & 3  (0..3) */
        jz      5f

        .p2align 4
4:
        vmovupd (%rax), %ymm4
        vmulpd  (%r9),  %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %r9
        decq    %r10
        jnz     4b

5:      /* ---- inner loop C: leftover scalar elements ---- */
        movq    %r11, %r10
        andq    $3, %r10                /* s = len & 3  (0..3) */
        jz      7f

        .p2align 4
6:
        vmovsd  (%rax), %xmm9
        vmulsd  (%r9),  %xmm9, %xmm9
        vaddsd   %xmm9, %xmm8, %xmm8
        addq    $8, %rax
        addq    $8, %r9
        decq    %r10
        jnz     6b

7:      /* ---- horizontal reduction and store of y[i] ---- */
        vaddpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm3, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
        vaddpd   %xmm1, %xmm0, %xmm0    /* 2 lanes left */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* move lane 1 to lane 0 */
        vaddsd   %xmm1, %xmm0, %xmm0
        vaddsd   %xmm8, %xmm0, %xmm0    /* add scalar remainder */
        vmovsd   %xmm0, (%rcx)          /* y[i] = result */

        leaq    (%rsi,%rdi,8), %rsi     /* next row of L: += 8*n bytes */
        addq    $8, %rcx                /* y pointer += 8 bytes */
        incq    %r11                    /* len = i+2 for next row */
        decq    %r8                     /* rows remaining-- */
        jnz     1b

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
