        .file   "dot.s"

/*
 * double dot(long n, const double *x, const double *y);
 *
 * x86-64 System V AMD64 ABI:
 *   rdi = n   (runtime value, n >= 1)
 *   rsi = x   (pointer to n doubles)
 *   rdx = y   (pointer to n doubles)
 *   result returned in xmm0
 *
 * Strategy:
 *   - 256-bit (AVX/AVX2) loop over 4 doubles at a time, fully unrolled by 4
 *     (4 independent accumulators -> high ILP), processing 16 doubles per
 *     iteration.
 *   - a shorter loop for the remaining 4-wide chunks,
 *   - a scalar SSE2 tail for the last n % 4 elements,
 *   - horizontal reduction at the end.
 *
 * Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512),
 * no external calls are made.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:

        /* --- accumulators ------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0          /* acc0 (4 doubles)       */
        vxorpd  %ymm1, %ymm1, %ymm1          /* acc1                   */
        vxorpd  %ymm2, %ymm2, %ymm2          /* acc2                   */
        vxorpd  %ymm3, %ymm3, %ymm3          /* acc3                   */
        vxorpd  %xmm4, %xmm4, %xmm4          /* scalar tail accumulator*/

        /* --- split n into full 4-wide chunks and a small remainder --- */
        movq    %rdi, %rax
        shrq    $2, %rax                     /* rax = n / 4            */
        movq    %rdi, %rcx
        andq    $3, %rcx                     /* rcx = n % 4            */

        cmpq    $4, %rax
        jb      .Lvec_tail

        /* --- main loop: 4 chunks (16 doubles, 128 bytes) per pass --- */
        .p2align 4
.Lvec_unroll:
        vmovupd  0(%rsi), %ymm5
        vmovupd  0(%rdx), %ymm6
        vmulpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm0, %ymm0

        vmovupd  32(%rsi), %ymm7
        vmovupd  32(%rdx), %ymm8
        vmulpd   %ymm8, %ymm7, %ymm7
        vaddpd   %ymm7, %ymm1, %ymm1

        vmovupd  64(%rsi), %ymm9
        vmovupd  64(%rdx), %ymm10
        vmulpd   %ymm10, %ymm9, %ymm9
        vaddpd   %ymm9, %ymm2, %ymm2

        vmovupd  96(%rsi), %ymm11
        vmovupd  96(%rdx), %ymm12
        vmulpd   %ymm12, %ymm11, %ymm11
        vaddpd   %ymm11, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lvec_unroll

        /* --- remaining 4-wide chunks (0..3 of them) ----------------- */
.Lvec_tail:
        testq   %rax, %rax
        jz      .Lscalar

        .p2align 4
.Lvec_loop:
        vmovupd  (%rsi), %ymm5
        vmovupd  (%rdx), %ymm6
        vmulpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rax
        jnz     .Lvec_loop

        /* --- scalar tail: 0..3 elements ---------------------------- */
.Lscalar:
        testq   %rcx, %rcx
        jz      .Lreduce

.Lscalar_loop:
        vmovsd   (%rsi), %xmm5
        vmulsd   (%rdx), %xmm5, %xmm5
        vaddsd   %xmm5, %xmm4, %xmm4
        addq     $8, %rsi
        addq     $8, %rdx
        decq     %rcx
        jnz     .Lscalar_loop

        /* --- horizontal reduction of the four accumulators ---------- */
.Lreduce:
        vaddpd        %ymm1, %ymm0, %ymm0
        vaddpd        %ymm2, %ymm0, %ymm0
        vaddpd        %ymm3, %ymm0, %ymm0
        vextractf128  $1, %ymm0, %xmm1      /* [b2,b3]                */
        vaddpd        %xmm1, %xmm0, %xmm0   /* [b0+b2, b1+b3]         */
        vmovhlps      %xmm0, %xmm0, %xmm1   /* [b1+b3, ...]           */
        vaddsd        %xmm1, %xmm0, %xmm0   /* b0+b1+b2+b3            */
        vaddsd        %xmm4, %xmm0, %xmm0   /* add scalar tail        */

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
