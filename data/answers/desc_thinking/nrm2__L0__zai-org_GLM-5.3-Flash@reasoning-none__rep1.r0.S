/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]).
 *
 * System V AMD64 (Linux): n -> %rdi, x -> %rsi, double result -> %xmm0.
 * Uses SSE2/AVX only (no AVX-512), calls no other function.
 */
        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* %xmm4 accumulates scalar sums (peel + tail) */
        vxorpd  %xmm4, %xmm4, %xmm4

        /*
         * Peel up to 3 elements so %rsi becomes 32-byte aligned before
         * the vector loop:  peel = ((-(uintptr)x) & 31) / 8, capped at n.
         */
        movq    %rsi, %rcx
        negq    %rcx
        andq    $31, %rcx
        shrq    $3, %rcx
        cmpq    %rdi, %rcx
        cmova   %rdi, %rcx              /* peel = min(peel, n)   */
        subq    %rcx, %rdi              /* remaining = n - peel  */

        testq   %rcx, %rcx
        je      .Laligned
.Lpeel:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1     /* s += x*x */
        vaddsd  %xmm1, %xmm4, %xmm4
        addq    $8, %rsi
        subq    $1, %rcx
        jne     .Lpeel

.Laligned:
        vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator A */
        vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator B */

        /* main loop: 8 doubles (two 32-byte blocks) per iteration */
        cmpq    $8, %rdi
        jb      .Lone4
.Lloop8:
        vmovupd  0(%rsi), %ymm0
        vmovupd 32(%rsi), %ymm1
        vmulpd   %ymm0, %ymm0, %ymm0
        vmulpd   %ymm1, %ymm1, %ymm1
        vaddpd   %ymm2, %ymm0, %ymm2
        vaddpd   %ymm3, %ymm1, %ymm3
        addq     $64, %rsi
        subq     $8, %rdi
        cmpq     $8, %rdi
        jae      .Lloop8

.Lone4:                                  /* one more 4-double block */
        cmpq    $4, %rdi
        jb      .Ltail
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm2
        addq    $32, %rsi
        subq    $4, %rdi

.Ltail:                                  /* 0..3 remaining elements */
        testq   %rdi, %rdi
        je      .Ldone
.Ltail_loop:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1     /* s += x*x */
        vaddsd  %xmm1, %xmm4, %xmm4
        addq    $8, %rsi
        subq    $1, %rdi
        jne     .Ltail_loop

.Ldone:
        /* horizontal reduction of the vector accumulators */
        vaddpd          %ymm3, %ymm2, %ymm2
        vextractf128    $1, %ymm2, %xmm1
        vaddpd          %xmm1, %xmm2, %xmm2
        vhaddpd         %xmm2, %xmm2, %xmm2
        vaddsd          %xmm2, %xmm4, %xmm4    /* add scalar tail sum  */

        vsqrtsd         %xmm4, %xmm0, %xmm0    /* result -> %xmm0      */
        vzeroupper
        ret
        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
