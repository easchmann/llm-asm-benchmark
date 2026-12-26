/*
 *  double dot(long n, const double *x, const double *y);
 *
 *  System V AMD64:  n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *
 *  Computes  s = 0; for i in [0, n): s += x[i] * y[i];  return s;
 *
 *  Strategy: 4 independent 4-lane AVX accumulators (16 elements/iteration),
 *  then a 4-wide loop, then a scalar loop for the last 0-3 elements, then a
 *  horizontal reduction.  All loads are unaligned (vmovupd / vmovsd), no
 *  alignment or length assumptions, no function calls, no AVX-512.
 *  Every callee-saved register is left untouched.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        testq   %rdi, %rdi              /* n <= 0 -> return 0.0 (defensive) */
        jle     .Lempty

        /* --- four independent 4-lane accumulators --------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rdi, %rcx              /* rcx = number of elements left */
        cmpq    $16, %rcx
        jb      .Lrest4

        /* --- main loop: 16 doubles per iteration ---------------------- */
        .p2align 4
.Lloop16:
        vmovupd (%rsi),           %ymm4
        vmovupd 32(%rsi),         %ymm5
        vmovupd 64(%rsi),         %ymm6
        vmovupd 96(%rsi),         %ymm7
        vmulpd  (%rdx),           %ymm4, %ymm4
        vmulpd  32(%rdx),         %ymm5, %ymm5
        vmulpd  64(%rdx),         %ymm6, %ymm6
        vmulpd  96(%rdx),         %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lloop16

        /* --- 4 doubles per iteration --------------------------------- */
        .p2align 4
.Lrest4:
        cmpq    $4, %rcx
        jb      .Lrest1
        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

        /* --- scalar tail: last 0..3 elements ------------------------- */
        .p2align 4
.Lrest1:
        vxorpd  %xmm4, %xmm4, %xmm4     /* tail sum */
        testq   %rcx, %rcx
        jz      .Lreduce
        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm5
        vmulsd  (%rdx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lloop1

        /* --- horizontal reduction of the four accumulators ----------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0     /* [a0+b0, a1+b1, a2+b2, a3+b3] */
        vaddpd  %ymm3, %ymm2, %ymm2     /* [c0+d0, c1+d1, c2+d2, c3+d3] */
        vaddpd  %ymm2, %ymm0, %ymm0     /* [s0, s1, s2, s3]             */
        vextractf128 $1, %ymm0, %xmm1   /* [s2, s3]                     */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [p, q] = [s0+s2, s1+s3]      */
        vpermilpd $1, %xmm0, %xmm1      /* [q, p]                       */
        vaddsd  %xmm1, %xmm0, %xmm0     /* total = p + q                */
        vaddsd  %xmm4, %xmm0, %xmm0     /* + scalar tail                */
        vzeroupper
        ret

.Lempty:
        vxorpd  %xmm0, %xmm0, %xmm0
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
