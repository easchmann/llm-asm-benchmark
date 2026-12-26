/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 argument registers:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * A and B are n x n row-major matrices, tmp/x/y have n elements.
 *
 * Inner kernels process 4 doubles at a time (AVX), with 4 accumulator
 * pairs unrolled over 16 elements per iteration.  The n % 4 tail is
 * done in scalar SSE2 code.  Only caller-saved registers are used, and
 * no function is called.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        vmovaps   %xmm0, %xmm14            /* xmm14 = alpha          */
        vmovaps   %xmm1, %xmm15            /* xmm15 = beta           */
        movq      %rdi, %r11               /* rows left              */

        .p2align 4
.Lrow:
        movq      %r8, %r10                /* r10 = x (row start)    */

        /* ---- zero the eight accumulators ---- */
        vpxor     %ymm0, %ymm0, %ymm0
        vpxor     %ymm1, %ymm1, %ymm1
        vpxor     %ymm2, %ymm2, %ymm2
        vpxor     %ymm3, %ymm3, %ymm3
        vpxor     %ymm4, %ymm4, %ymm4
        vpxor     %ymm5, %ymm5, %ymm5
        vpxor     %ymm6, %ymm6, %ymm6
        vpxor     %ymm7, %ymm7, %ymm7

        /* ---- main loop: 16 elements (4 blocks of 4) per iteration ---- */
        movq      %rdi, %rax
        shrq      $4, %rax                 /* n / 16                 */
        testq     %rax, %rax
        je        .Lmid
        .p2align 4
.Lbig:
        vmovupd   0(%rsi),  %ymm8
        vmovupd   0(%rdx),  %ymm9
        vmovupd   0(%r10),  %ymm10
        vmulpd    %ymm8, %ymm10, %ymm11    /* A * x                  */
        vmulpd    %ymm9, %ymm10, %ymm12    /* B * x                  */
        vaddpd    %ymm11, %ymm0, %ymm0
        vaddpd    %ymm12, %ymm4, %ymm4

        vmovupd   32(%rsi), %ymm8
        vmovupd   32(%rdx), %ymm9
        vmovupd   32(%r10), %ymm10
        vmulpd    %ymm8, %ymm10, %ymm11
        vmulpd    %ymm9, %ymm10, %ymm12
        vaddpd    %ymm11, %ymm1, %ymm1
        vaddpd    %ymm12, %ymm5, %ymm5

        vmovupd   64(%rsi), %ymm8
        vmovupd   64(%rdx), %ymm9
        vmovupd   64(%r10), %ymm10
        vmulpd    %ymm8, %ymm10, %ymm11
        vmulpd    %ymm9, %ymm10, %ymm12
        vaddpd    %ymm11, %ymm2, %ymm2
        vaddpd    %ymm12, %ymm6, %ymm6

        vmovupd   96(%rsi), %ymm8
        vmovupd   96(%rdx), %ymm9
        vmovupd   96(%r10), %ymm10
        vmulpd    %ymm8, %ymm10, %ymm11
        vmulpd    %ymm9, %ymm10, %ymm12
        vaddpd    %ymm11, %ymm3, %ymm3
        vaddpd    %ymm12, %ymm7, %ymm7

        addq      $128, %rsi
        addq      $128, %rdx
        addq      $128, %r10
        decq      %rax
        jne       .Lbig

        /* ---- remaining blocks of 4 doubles: (n/4) % 4 of them ---- */
.Lmid:
        movq      %rdi, %rax
        shrq      $2, %rax
        andq      $3, %rax
        testq     %rax, %rax
        je        .Lred
        .p2align 4
.Lmidloop:
        vmovupd   (%rsi), %ymm8
        vmovupd   (%rdx), %ymm9
        vmovupd   (%r10), %ymm10
        vmulpd    %ymm8, %ymm10, %ymm11
        vmulpd    %ymm9, %ymm10, %ymm12
        vaddpd    %ymm11, %ymm0, %ymm0
        vaddpd    %ymm12, %ymm4, %ymm4
        addq      $32, %rsi
        addq      $32, %rdx
        addq      $32, %r10
        decq      %rax
        jne       .Lmidloop

        /* ---- horizontal reduction of the vector accumulators ---- */
.Lred:
        vaddpd    %ymm1, %ymm0, %ymm0
        vaddpd    %ymm2, %ymm0, %ymm0
        vaddpd    %ymm3, %ymm0, %ymm0
        vaddpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm6, %ymm4, %ymm4
        vaddpd    %ymm7, %ymm4, %ymm4

        vextractf128 $1,  %ymm0, %xmm1
        vaddpd    %xmm1, %xmm0, %xmm0
        vpermilpd $1,    %xmm0, %xmm1
        vaddsd    %xmm1, %xmm0, %xmm0      /* xmm0[0] = sum A        */

        vextractf128 $1,  %ymm4, %xmm2
        vaddpd    %xmm2, %xmm4, %xmm3
        vpermilpd $1,    %xmm3, %xmm2
        vaddsd    %xmm2, %xmm3, %xmm3      /* xmm3[0] = sum B        */

        /* ---- scalar tail: n % 4 elements ---- */
        movq      %rdi, %rax
        andq      $3, %rax
        testq     %rax, %rax
        je        .Lstore
.Ltail:
        vmovsd    (%rsi), %xmm8
        vmulsd    (%r10), %xmm8, %xmm8
        vaddsd    %xmm8, %xmm0, %xmm0
        vmovsd    (%rdx), %xmm9
        vmulsd    (%r10), %xmm9, %xmm9
        vaddsd    %xmm9, %xmm3, %xmm3
        addq      $8, %rsi
        addq      $8, %rdx
        addq      $8, %r10
        decq      %rax
        jne       .Ltail

        /* ---- store tmp[i] and y[i] = alpha*tmp[i] + beta*sumB ---- */
.Lstore:
        vmovsd    %xmm0, (%rcx)             /* tmp[i] = sum A         */
        vmulsd    %xmm0, %xmm14, %xmm1      /* alpha * tmp[i]         */
        vmulsd    %xmm3, %xmm15, %xmm2      /* beta  * sum B          */
        vaddsd    %xmm2, %xmm1, %xmm1
        vmovsd    %xmm1, (%r9)              /* y[i]                   */

        addq      $8, %rcx
        addq      $8, %r9
        decq      %r11
        jne       .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
