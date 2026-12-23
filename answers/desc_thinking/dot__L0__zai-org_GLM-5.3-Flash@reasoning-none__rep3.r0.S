/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 (Linux), AT&T syntax:
 *   n in %rdi, x in %rsi, y in %rdx, result returned in %xmm0.
 *
 * Uses 256-bit AVX (no FMA3, no AVX-512): multiply and add are kept as
 * separate vmulpd/vaddpd.  The bulk is processed 16 doubles per iteration
 * with four independent accumulators; remaining multiples of 4 use one
 * 4-wide accumulator; the last few elements are summed one at a time in
 * program order.  All memory accesses are unaligned-safe (vmovupd,
 * VEX-encoded FP arithmetic does not require alignment).
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
.cfi_startproc
        /* ymm0..ymm3: four independent vector accumulators */
        vpxor    %xmm0, %xmm0, %xmm0
        vpxor    %xmm1, %xmm1, %xmm1
        vpxor    %xmm2, %xmm2, %xmm2
        vpxor    %xmm3, %xmm3, %xmm3

        /* ---- main loop: 16 doubles (4 x 4-wide chunks) per iteration ---- */
        movq     %rdi, %rax
        andq     $-16, %rax              /* elements covered by this loop */
        leaq     (%rsi,%rax,8), %r8      /* end pointer for this part      */
.Lloop16:
        vmovupd    0(%rsi), %ymm4
        vmovupd   32(%rsi), %ymm5
        vmovupd   64(%rsi), %ymm6
        vmovupd   96(%rsi), %ymm7
        vmulpd      (%rdx), %ymm4, %ymm4
        vaddpd      %ymm4, %ymm0, %ymm0
        vmulpd     32(%rdx), %ymm5, %ymm5
        vaddpd      %ymm5, %ymm1, %ymm1
        vmulpd     64(%rdx), %ymm6, %ymm6
        vaddpd      %ymm6, %ymm2, %ymm2
        vmulpd     96(%rdx), %ymm7, %ymm7
        vaddpd      %ymm7, %ymm3, %ymm3
        addq      $128, %rsi
        addq      $128, %rdx
        cmpq      %r8, %rsi
        jb      .Lloop16

        /* ---- middle loop: remaining full 4-element blocks ---- */
        movq     %rdi, %rax
        andq     $15, %rax
        andq     $-4, %rax
        leaq     (%rsi,%rax,8), %r8      /* if count is 0, loop is skipped */
.Lloop4:
        vmovupd    0(%rsi), %ymm4
        vmulpd       (%rdx), %ymm4, %ymm4
        vaddpd       %ymm4, %ymm0, %ymm0
        addq      $32, %rsi
        addq      $32, %rdx
        cmpq      %r8, %rsi
        jb      .Lloop4

        /* ---- tail loop: remaining 0..3 elements, one at a time ---- */
        movq     %rdi, %rax
        andq     $3, %rax
        jz      .Lcombine
.Lloop1:
        vmovsd    0(%rsi), %xmm8
        vmulsd    0(%rdx), %xmm8, %xmm8
        vaddsd    %xmm8, %xmm0, %xmm0
        addq      $8, %rsi
        addq      $8, %rdx
        decq      %rax
        jnz      .Lloop1

.Lcombine:
        /* fold the four accumulators into a single scalar */
        vextractf128 $1, %ymm0, %xmm8
        vaddpd     %xmm8, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm8
        vaddpd     %xmm8, %xmm1, %xmm1
        vextractf128 $1, %ymm2, %xmm8
        vaddpd     %xmm8, %xmm2, %xmm2
        vextractf128 $1, %ymm3, %xmm8
        vaddpd     %xmm8, %xmm3, %xmm3
        vaddpd     %xmm1, %xmm0, %xmm0
        vaddpd     %xmm3, %xmm2, %xmm2
        vaddpd     %xmm2, %xmm0, %xmm0

        vunpckhpd  %xmm0, %xmm0, %xmm8   /* xmm8 = {hi, hi} */
        vaddsd     %xmm8, %xmm0, %xmm0   /* low  = low + high */

.Ldone:
        vzeroupper
        ret
.cfi_endproc
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
