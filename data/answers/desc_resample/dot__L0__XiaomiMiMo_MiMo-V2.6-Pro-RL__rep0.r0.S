/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *
 * Vectorised implementation:
 *   - main loop: 16 elements per iteration, 4 independent ymm accumulators
 *   - then a 4 element/iteration vector loop for the remainder
 *   - then a scalar loop for the last 0..3 elements
 *   - finally a horizontal reduction.
 *
 * Only AVX-class instructions are used (packed-double ymm ops, vhaddpd,
 * vextractf128, vmulsd/vaddsd).  No AVX-512, no FMA, no calls.
 * Loads are unaligned (vmovupd) so no alignment assumptions are made.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4

dot:
        vxorpd  %ymm0, %ymm0, %ymm0      /* acc 0 */
        vxorpd  %ymm1, %ymm1, %ymm1      /* acc 1 */
        vxorpd  %ymm2, %ymm2, %ymm2      /* acc 2 */
        vxorpd  %ymm3, %ymm3, %ymm3      /* acc 3 */
        vxorpd  %ymm4, %ymm4, %ymm4      /* acc 4 (4-wide tail) */
        vxorpd  %xmm9, %xmm9, %xmm9      /* acc 9 (scalar tail) */

        mov     %rdi, %rax
        shr     $4, %rax                  /* number of 16-element blocks */
        jz      .Lrest

        .p2align 4
.Lb16:
        vmovupd (%rsi),       %ymm8       /* x[i .. i+3]   */
        vmovupd 32(%rsi),     %ymm9       /* x[i+4 .. i+7] */
        vmovupd 64(%rsi),     %ymm10
        vmovupd 96(%rsi),     %ymm11
        vmovupd (%rdx),       %ymm12
        vmovupd 32(%rdx),     %ymm13
        vmovupd 64(%rdx),     %ymm14
        vmovupd 96(%rdx),     %ymm15

        vmulpd  %ymm12, %ymm8,  %ymm8
        vmulpd  %ymm13, %ymm9,  %ymm9
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm15, %ymm11, %ymm11

        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        add     $128, %rsi
        add     $128, %rdx
        dec     %rax
        jnz     .Lb16

.Lrest:
        mov     %edi, %r8d
        and     $15, %r8d                 /* remaining elements: n & 15 */
        cmp     $4, %r8d
        jb      .Lscalar

        .p2align 4
.Lb4:                                     /* 4 elements per iteration */
        vmovupd (%rsi), %ymm8
        vmovupd (%rdx), %ymm12
        vmulpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm8,  %ymm4, %ymm4
        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %r8d
        cmp     $4, %r8d
        jae     .Lb4

.Lscalar:                                 /* last 0..3 elements */
        test    %r8d, %r8d
        jz      .Lreduce

.Ls1:
        vmovsd  (%rsi), %xmm8
        vmulsd  (%rdx), %xmm8, %xmm8
        vaddsd  %xmm8,  %xmm9, %xmm9
        add     $8, %rsi
        add     $8, %rdx
        dec     %r8d
        jnz     .Ls1

.Lreduce:                                 /* horizontal reduction */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0[0] = full vector sum */
        vaddsd  %xmm9, %xmm0, %xmm0       /* add scalar tail */
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
