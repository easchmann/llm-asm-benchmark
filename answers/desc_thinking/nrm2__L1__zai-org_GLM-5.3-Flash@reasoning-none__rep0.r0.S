/*
 * nrm2.S - double nrm2(long n, const double *x)
 *
 * Computes sqrt( sum_{i=0}^{n-1} x[i] * x[i] ), System V AMD64 ABI:
 *   n in %rdi, x in %rsi, result (double) in %xmm0.
 *
 * Bulk of the array is processed with 256-bit AVX (4 doubles per
 * iteration); the last 0..3 elements are handled with scalar
 * VEX-encoded SSE. No AVX-512, no external calls. Prefixing every
 * SSE operation with 'v' keeps everything VEX-encoded (no AVX/SSE
 * transition penalties).
 *
 * Registers used: rdi, rsi, xmm0-3, ymm0, ymm1 (all caller-saved).
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* zero the accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator (4 doubles) = 0 */
        vxorpd  %xmm2, %xmm2, %xmm2     /* scalar accumulator (tail)      = 0 */

.Lloop4:
        cmpq    $4, %rdi                /* while (n >= 4)                 */
        jb      .Ltail
        vmovupd (%rsi), %ymm0           /* load x[i .. i+3]               */
        vmulpd  %ymm0, %ymm0, %ymm0     /* square each element            */
        vaddpd  %ymm0, %ymm1, %ymm1     /* acc += squares                 */
        addq    $32, %rsi               /* advance to next 4 doubles      */
        subq    $4, %rdi
        jmp     .Lloop4

        /* remaining n & 3 elements, one at a time */
.Ltail:
        testq   %rdi, %rdi
        je      .Lreduce
.Ltail_loop:
        vmovsd  (%rsi), %xmm0           /* x[i]                           */
        vmulsd  %xmm0, %xmm0, %xmm0     /* x[i] * x[i]                    */
        vaddsd  %xmm0, %xmm2, %xmm2     /* scalar acc += square           */
        addq    $8, %rsi
        decq    %rdi
        jne     .Ltail_loop

        /* horizontal reduction of the 4-lane vector accumulator */
.Lreduce:
        vextractf128 $1, %ymm1, %xmm0   /* xmm0 = [ v2 | v3 ]             */
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [ v0+v2 | v1+v3 ]       */
        vpermilpd $1, %xmm0, %xmm3      /* xmm3 = [ v1+v3 | v0+v2 ]       */
        vaddsd  %xmm3, %xmm0, %xmm0     /* xmm0[63:0] = (v0+v2)+(v1+v3)   */
        vaddsd  %xmm0, %xmm2, %xmm2     /* add in the scalar tail sum     */
        vsqrtsd %xmm2, %xmm2, %xmm0     /* result = sqrt(total)           */
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
