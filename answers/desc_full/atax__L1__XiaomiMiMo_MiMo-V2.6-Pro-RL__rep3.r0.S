/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64 ABI:
 *   m   : %rdi      n  : %rsi      A   : %rdx
 *   x   : %rcx      y  : %r8       tmp : %r9
 *
 * Uses AVX2 (256-bit) for the main loops, AVX/SSE2 for the tails.
 * No callee-saved registers are touched and no stack frame is created,
 * so no push/pop/call is needed at all.
 *
 * Register usage inside the loops:
 *   %rdi : remaining rows            %rsi : n (constant)
 *   %rdx : current row of A          %rcx : x (constant)
 *   %r8  : current column-window of y %r9 : current tmp element
 *   %rax : loop counter              %r10,%r11 : element pointers
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:

/* --------------------------------------------------------------------
 * 1) Zero y[0 .. n-1]
 * -------------------------------------------------------------------- */
        movq    %rsi, %rax              /* rax = n (number of elements) */
        movq    %r8,  %r10              /* r10 = y                       */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = 0.0                    */

        cmpq    $4, %rax
        jb      .Lzero_tail
.Lzero_vec:                             /* 4 doubles per iteration       */
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_vec
.Lzero_tail:
        cmpq    $2, %rax
        jb      .Lzero_one
        vmovupd %xmm0, (%r10)           /* 2 more doubles                 */
        addq    $16, %r10
        subq    $2, %rax
.Lzero_one:
        testq   %rax, %rax
        jz      .Lzero_done
        vmovsd  %xmm0, (%r10)           /* last double                    */
.Lzero_done:

/* --------------------------------------------------------------------
 * 2) Loop over the rows
 * -------------------------------------------------------------------- */
        .p2align 4
.Lrow:

/* ---- (a) tmp[i] = sum_j A[i][j] * x[j] ---- */

        vpxor   %ymm0, %ymm0, %ymm0     /* accumulator 0                 */
        vpxor   %ymm1, %ymm1, %ymm1     /* accumulator 1                 */
        movq    %rsi, %rax              /* rax = n                       */
        movq    %rdx, %r11              /* pA = A row                    */
        movq    %rcx, %r10              /* px = x                        */

        cmpq    $8, %rax
        jb      .Ldot_vec4
        .p2align 4
.Ldot_vec8:                             /* 8 doubles per iteration       */
        vmovupd (%r11),   %ymm2
        vmovupd 32(%r11), %ymm3
        vmovupd (%r10),   %ymm4
        vmovupd 32(%r10), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r11
        addq    $64, %r10
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Ldot_vec8

.Ldot_vec4:                             /* one 4-wide block if enough    */
        cmpq    $4, %rax
        jb      .Ldot_reduce
        vmovupd (%r11), %ymm2
        vmovupd (%r10), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rax

.Ldot_reduce:                           /* fold the vector sums          */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper 128 bits         */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [s0+s2 , s1+s3]               */
        vpermilpd $1, %xmm0, %xmm1      /* xmm1[0] = s1+s3               */
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = total               */

.Ldot_scalar:                           /* up to 3 remaining elements    */
        testq   %rax, %rax
        jz      .Ldot_done
.Ldot_sloop:
        vmovsd  (%r11), %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r11
        addq    $8, %r10
        subq    $1, %rax
        jnz     .Ldot_sloop
.Ldot_done:
        vmovsd  %xmm0, (%r9)            /* tmp[i] = sum                  */

/* ---- (b) y[j] += A[i][j] * tmp[i]  (each j independent) ---- */

        vbroadcastsd (%r9), %ymm2       /* ymm2 = [t,t,t,t]              */
        movq    %rsi, %rax              /* rax = n                       */
        movq    %rdx, %r11              /* pA = A row                    */
        movq    %r8,  %r10              /* py = y                        */

        cmpq    $4, %rax
        jb      .Laxpy_vec2
        .p2align 4
.Laxpy_vec4:
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1     /* A * t                         */
        vaddpd  %ymm1, %ymm0, %ymm0     /* + y                           */
        vmovupd %ymm0, (%r10)
        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Laxpy_vec4

.Laxpy_vec2:
        cmpq    $2, %rax
        jb      .Laxpy_scalar
        vmovupd (%r10), %xmm0
        vmovupd (%r11), %xmm1
        vmulpd  %xmm2, %xmm1, %xmm1     /* low 128 bits of ymm2 = [t,t]  */
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%r10)
        addq    $16, %r11
        addq    $16, %r10
        subq    $2, %rax

.Laxpy_scalar:
        testq   %rax, %rax
        jz      .Laxpy_done
.Laxpy_sloop:
        vmovsd  (%r10), %xmm0
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r11
        addq    $8, %r10
        subq    $1, %rax
        jnz     .Laxpy_sloop
.Laxpy_done:

/* ---- next row: r11 and r10 already point past the current row ----- */
        movq    %r11, %rdx              /* A  += n elements              */
        movq    %r10, %r8               /* y  += n elements              */
        addq    $8, %r9                 /* tmp += 1 element              */
        subq    $1, %rdi                /* --m                           */
        jnz     .Lrow

        vzeroupper
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
