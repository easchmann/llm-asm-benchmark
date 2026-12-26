.section .text
.globl dot
.type dot, @function
dot:
    /* 
     * double dot(long n, const double *x, const double *y)
     * RDI = n, RSI = x, RDX = y
     * Return value in XMM0
     */

    /* Initialize 4 YMM accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Calculate loop counts */
    mov     %rdi, %rax            /* rax = n */
    mov     %rax, %rcx            /* rcx = n */
    and     $15, %rcx             /* rcx = n % 16 (scalar remainder) */
    shr     $4, %rax              /* rax = n / 16 (vector iterations) */
    je      .Lscalar_start        /* Skip vector loop if n < 16 */

    /* Main vector loop: processes 16 doubles (128 bytes) per iteration */
    .p2align 4
.Lvector_loop:
    /* Accumulator 0: elements 0-3 */
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* Accumulator 1: elements 4-7 */
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Accumulator 2: elements 8-11 */
    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* Accumulator 3: elements 12-15 */
    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $128, %rsi
    add     $128, %rdx
    dec     %rax
    jne     .Lvector_loop

.Lscalar_start:
    /* Horizontal reduction of the 4 YMM accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0   /* acc0 += acc1 */
    vaddpd  %ymm3, %ymm2, %ymm2   /* acc2 += acc3 */
    vaddpd  %ymm2, %ymm0, %ymm0   /* acc0 += acc2 */

    /* ymm0 now holds 4 partial sums. Reduce to scalar in xmm0. */
    vextractf128 $1, %ymm0, %xmm1 /* Extract high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0 /* Add high and low halves */
    vhaddpd      %xmm0, %xmm0, %xmm0 /* Horizontal add: xmm0[0] = total sum */

    /* Scalar remainder loop */
    test    %rcx, %rcx
    je      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1         /* Load x[i] */
    vmulsd  (%rdx), %xmm1, %xmm1  /* Multiply by y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0   /* Accumulate */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jne     .Lscalar_loop

.Ldone:
    ret

.size dot, .-dot
