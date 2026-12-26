/* nrm2(n, x) -> sqrt(sum x[i]*x[i]),  x86-64 Linux, System V, GNU as (AT&T).
 *
 * rdi = n (long), rsi = x (const double *), return value in xmm0.
 * Uses only SSE2/AVX/AVX2 (no AVX-512), never calls another function,
 * touches no callee-saved registers and no stack.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        movq    %rdi, %rcx
        shrq    $3, %rcx              /* rcx = n >>> 3  (number of 8-element blocks) */
        movq    %rdi, %rdx
        andq    $7, %rdx              /* rdx = n & 7    (leftover elements, 0..7)     */
        movq    %rsi, %rax            /* rax = running pointer p = x                 */

        /* accumulators: A = ymm2 (block lanes 0..3), B = ymm3 (block lanes 4..7),
           tails: ymm4 (4-elem), ymm5 (2-elem), ymm6 (1-elem)  -- all start at +0.0 */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6

        testq   %rcx, %rcx
        je      .Lnrm2_tail

        .p2align 4
.Lnrm2_block:                           /* 8 doubles = 64 bytes per iteration */
        vmovupd (%rax), %ymm0           /* load x[i..i+3]   (unaligned, safe) */
        vmulpd  %ymm0, %ymm0, %ymm0     /* square           */
        vaddpd  %ymm0, %ymm2, %ymm2     /* accumulate lane-wise */
        vmovupd 32(%rax), %ymm1         /* load x[i+4..i+7] */
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $64, %rax
        decq    %rcx
        jne     .Lnrm2_block

.Lnrm2_tail:                            /* rdx = n & 7 remaining elements */
        testb   $4, %dl
        je      .Lnrm2_no4
        vmovupd (%rax), %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $32, %rax
.Lnrm2_no4:
        testb   $2, %dl
        je      .Lnrm2_no2
        vmovupd (%rax), %xmm0
        vmulpd  %xmm0, %xmm0, %xmm0     /* VEX 128-bit, no AVX/SSE transition */
        vaddpd  %xmm0, %xmm5, %xmm5     /* writes xmm5: upper YMM lanes become 0 */
        addq    $16, %rax
.Lnrm2_no2:
        testb   $1, %dl
        je      .Lnrm2_no1
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6     /* lane 0 only */
        addq    $8, %rax
.Lnrm2_no1:

        /* --- horizontal reduction of the 4-lane main accumulators --- */
        vaddpd  %ymm3, %ymm2, %ymm0           /* A = sum of both chains, 4 lanes */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0           /* (p0+p2, p1+p3) */
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0           /* scalar A */

        /* 4-element tail accumulator */
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm2           /* (q0+q2, q1+q3) */
        vpermilpd $1, %xmm2, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2           /* scalar B */
        vaddsd  %xmm2, %xmm0, %xmm0           /* A + B */

        /* 2-element tail accumulator (low 2 lanes) */
        vpermilpd $1, %xmm5, %xmm1
        vaddsd  %xmm1, %xmm5, %xmm1           /* scalar C */
        vaddsd  %xmm1, %xmm0, %xmm0

        /* 1-element tail accumulator (lane 0) */
        vaddsd  %xmm6, %xmm0, %xmm0           /* + D */

        vsqrtsd %xmm0, %xmm0, %xmm0           /* result in xmm0 */
        vzeroupper
        ret
        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
