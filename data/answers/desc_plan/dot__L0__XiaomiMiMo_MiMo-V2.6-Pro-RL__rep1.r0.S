/*
 * dot(long n, const double *x, const double *y)
 *   System V AMD64: %rdi = n, %rsi = x, %rdx = y, result in %xmm0.
 *
 * Structure (matches plan):
 *   phase A : floor(n/16) blocks of 16 elements (4 ymm loads per array)
 *   phase B : ((floor(n/4)) mod 4) blocks of 4 elements
 *   phase C : n mod 4 single elements
 *   then a tree reduction of the 4 accumulators + scalar tail.
 *
 * All loads are unaligned (VMOVUPD / VMOVSD), because only 8-byte
 * alignment of the arrays is guaranteed.  No FMA is used (SSE2/AVX/AVX2
 * only), no other function is called, no stack is used.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* ---- setup: split n = 16*a + 4*b + c, a>=0, b in [0,3], c in [0,3] */
        movq    %rdi, %rcx              /* a = n >> 4          (phase A count) */
        shrq    $4, %rcx
        movq    %rdi, %r8               /* b = (n >> 2) & 3    (phase B count) */
        shrq    $2, %r8
        andq    $3, %r8
        movq    %rdi, %r9               /* c = n & 3           (phase C count) */
        andq    $3, %r9

        /* accumulators (4-lane packed doubles) + scalar tail accumulator */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm7, %xmm7, %xmm7

        /* ---- phase A: 16 elements (128 bytes) per iteration ---- */
        testq   %rcx, %rcx
        je      .Lphase_B
        .p2align 4
.Lloop_A:
        vmovupd  0(%rsi), %ymm5         /* x[16k+0..3]   */
        vmovupd  0(%rdx), %ymm6         /* y[16k+0..3]   */
        vmulpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm1, %ymm1

        vmovupd 32(%rsi), %ymm5         /* x[16k+4..7]   */
        vmovupd 32(%rdx), %ymm6         /* y[16k+4..7]   */
        vmulpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm2, %ymm2

        vmovupd 64(%rsi), %ymm5         /* x[16k+8..11]  */
        vmovupd 64(%rdx), %ymm6         /* y[16k+8..11]  */
        vmulpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm3, %ymm3

        vmovupd 96(%rsi), %ymm5         /* x[16k+12..15] */
        vmovupd 96(%rdx), %ymm6         /* y[16k+12..15] */
        vmulpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm4, %ymm4

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rcx
        jne     .Lloop_A

        /* ---- phase B: leftover groups of 4 elements (32 bytes) ---- */
.Lphase_B:
        testq   %r8, %r8
        je      .Lphase_C
.Lloop_B:
        vmovupd (%rsi), %ymm5
        vmovupd (%rdx), %ymm6
        vmulpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm1, %ymm1

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %r8
        jne     .Lloop_B

        /* ---- phase C: scalar tail, n mod 4 single elements ---- */
.Lphase_C:
        testq   %r9, %r9
        je      .Lreduce
.Lloop_C:
        vmovsd  (%rsi), %xmm5           /* one double from x */
        vmovsd  (%rdx), %xmm6           /* one double from y */
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r9
        jne     .Lloop_C

        /* ---- reduction and return ---- */
.Lreduce:
        vaddpd  %ymm2, %ymm1, %ymm1     /* 4-lane: acc1 += acc2          */
        vaddpd  %ymm4, %ymm3, %ymm3     /* 4-lane: acc3 += acc4          */
        vaddpd  %ymm3, %ymm1, %ymm1     /* 4-lane: acc1 += acc3          */
        vextractf128 $1, %ymm1, %xmm2   /* high 128 bits                 */
        vaddpd  %xmm2, %xmm1, %xmm1     /* 2 lanes left                  */
        vhaddpd %xmm1, %xmm1, %xmm1     /* 1 lane left = vector sum      */
        vaddsd  %xmm7, %xmm1, %xmm0     /* + scalar tail -> return reg   */
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
