/*
 *  double nrm2(long n, const double *x)
 *
 *      s = 0; for (i = 0; i < n; i++) s += x[i]*x[i];
 *      return sqrt(s);
 *
 *  System V AMD64 ABI:  n -> %rdi, x -> %rsi, result -> %xmm0
 *
 *  GNU assembler, AT&T syntax.  Uses AVX (SSE2/AVX2 subset), no AVX-512.
 *  No calls to other functions, no assumptions on n (n >= 1 at run time).
 *
 *  Vectorised accumulation over 8 doubles per pass using two YMM
 *  accumulators, a 4-double catch-up block, and a scalar tail of 0..3
 *  doubles; finally a tree-reduction and vsqrtsd.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2,@function
nrm2:
        .cfi_startproc

        vxorpd  %ymm0, %ymm0, %ymm0          /* partial sums 0..3            */
        vxorpd  %ymm3, %ymm3, %ymm3          /* partial sums 4..7            */

        cmpq    $8, %rdi
        jb      .Llt8

        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm1                 /* x[0..3] of the block         */
        vmovupd 32(%rsi), %ymm2               /* x[4..7] of the block         */
        addq    $64, %rsi
        vmulpd  %ymm1, %ymm1, %ymm1
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm3, %ymm3
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lloop8

.Llt8:
        cmpq    $4, %rdi
        jb      .Ltail
        vmovupd (%rsi), %ymm1                 /* one more vector of 4         */
        addq    $32, %rsi
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        subq    $4, %rdi

.Ltail:                                      /* 0..3 elements left           */
        vxorpd  %xmm4, %xmm4, %xmm4          /* scalar partial sum           */
        testq   %rdi, %rdi
        jz      .Lreduce
.Lscalar:
        vmovsd  (%rsi), %xmm1
        addq    $8, %rsi
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        decq    %rdi
        jnz     .Lscalar

.Lreduce:
        vaddpd      %ymm3, %ymm0, %ymm0      /* 8 partials -> 4              */
        vextractf128 $1, %ymm0, %xmm1         /* 4 -> 2 + 2                   */
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1          /* swap the two halves          */
        vaddsd      %xmm1, %xmm0, %xmm0       /* 2 -> 1                       */
        vaddsd      %xmm4, %xmm0, %xmm0       /* add scalar tail sum          */
        vsqrtsd     %xmm0, %xmm0, %xmm0       /* sqrt                         */
        vzeroupper
        ret

        .cfi_endproc
        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
