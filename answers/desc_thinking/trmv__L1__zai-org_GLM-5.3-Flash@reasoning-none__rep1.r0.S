/* call-id: 042139 */
/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * For each row i:  y[i] = sum_{j=0..i} L[i][j] * x[j]
 * L is n x n, row-major; entries above the diagonal are ignored.
 *
 * System V AMD64 args: rdi = n, rsi = L, rdx = x, rcx = y.
 * Uses AVX (VEX-encoded) instructions only, no AVX-512, no calls.
 *
 * Register usage:
 *   rdi - rows remaining (loop counter, counts down from n)
 *   rsi - saved n
 *   rdx - base pointer of x
 *   rcx - output pointer (y), advances 8 bytes per row
 *   r8  - row stride of L in bytes (n * 8)
 *   r9  - base pointer of the current row of L
 *   rax - elements remaining in current row (m = i + 1)
 *   r10 - walk pointer into current row of L
 *   r11 - walk pointer into x
 *   ymm4, ymm5 - vector accumulators
 *   xmm2       - scalar accumulator for the 1..3 element tail
 *   xmm0, xmm1 - temporaries
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        movq    %rdi, %r8               /* r8 = n */
        shlq    $3, %r8                 /* r8 = n * 8 = row stride in bytes */
        movq    %rsi, %r9               /* r9 = current row base = L */
        movq    %rdi, %rsi              /* rsi = saved n (rsi no longer needed) */

.Lrow_loop:
        /* rax = m = elements to process in this row = i + 1,
           where i = n - rows-remaining (rdi counts down from n). */
        movq    %rsi, %rax
        subq    %rdi, %rax              /* rax = n - remaining = i */
        incq    %rax                    /* rax = m = i + 1 */

        movq    %r9, %r10               /* r10 = walk pointer into L's row */
        movq    %rdx, %r11              /* r11 = walk pointer into x */

        vxorps  %ymm4, %ymm4, %ymm4     /* vector accumulator 0 = 0 */
        vxorps  %ymm5, %ymm5, %ymm5     /* vector accumulator 1 = 0 */
        vxorps  %xmm2, %xmm2, %xmm2     /* scalar tail accumulator = 0 */

        cmpq    $8, %rax
        jb      .Lmul4

        .p2align 4
.Lmul8:                                 /* --- 8 elements per iteration --- */
        vmovupd (%r10), %ymm0           /* L[i][j .. j+3] */
        vmovupd 32(%r10), %ymm1         /* L[i][j+4 .. j+7] */
        vmulpd  (%r11), %ymm0, %ymm0    /* * x[j .. j+3] */
        vmulpd  32(%r11), %ymm1, %ymm1  /* * x[j+4 .. j+7] */
        vaddpd  %ymm0, %ymm4, %ymm4     /* accumulate into acc0 */
        vaddpd  %ymm1, %ymm5, %ymm5     /* accumulate into acc1 */
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lmul8

.Lmul4:
        cmpq    $4, %rax
        jb      .Ltail

        .p2align 4
.Lmul4_loop:                            /* --- 4 elements per iteration --- */
        vmovupd (%r10), %ymm0
        vmulpd  (%r11), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lmul4_loop

.Ltail:                                 /* --- 1..3 leftover elements, scalar --- */
        testq   %rax, %rax
        je      .Lreduce
.Ltail_loop:
        vmovsd  (%r10), %xmm0
        vmulsd  (%r11), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jne     .Ltail_loop

.Lreduce:                               /* --- horizontal sum -> y[i] --- */
        vextractf128 $1, %ymm4, %xmm0   /* high lanes of acc0 */
        vextractf128 $1, %ymm5, %xmm1   /* high lanes of acc1 */
        vaddpd  %xmm0, %xmm4, %xmm4     /* lanes: a0+a2 | a1+a3 */
        vaddpd  %xmm1, %xmm5, %xmm5     /* lanes: b0+b2 | b1+b3 */
        vaddpd  %xmm5, %xmm4, %xmm4     /* lanes: (a0+a2)+(b0+b2) | (a1+a3)+(b1+b3) */
        vaddsd  %xmm2, %xmm4, %xmm4     /* fold in scalar tail (zero if none) */
        vpermilpd $1, %xmm4, %xmm0      /* swap lanes */
        vaddsd  %xmm0, %xmm4, %xmm4     /* complete sum in low lane */
        vmovsd  %xmm4, (%rcx)           /* store y[i] */

        addq    $8, %rcx                /* next y element */
        addq    %r8, %r9                /* next row of L */
        decq    %rdi                    /* rows remaining */
        jne     .Lrow_loop

        vzeroupper
        ret
        .size   trmv, .-trmv
