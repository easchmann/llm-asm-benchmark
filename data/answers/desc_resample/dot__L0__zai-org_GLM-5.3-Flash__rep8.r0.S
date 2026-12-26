/* dot.S — double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = x, rdx = y, result in xmm0.
 *
 * Strategy: process 4 doubles per iteration with AVX (256-bit,
 * unaligned loads), do a horizontal reduction of the 4-lane
 * accumulator, then handle the remaining (n % 4) elements with a
 * scalar SSE2 loop. The scalar remainder is accumulated into xmm0
 * after the vector block has been reduced.
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* zero the 4-lane vector accumulator */
    vxorpd      %ymm0, %ymm0, %ymm0

    /* rax = n - (n % 4) : number of elements handled vectorized */
    movq        %rdi, %rax
    andq        $-4, %rax

    /* r8 = n % 4 : number of remainder elements */
    movq        %rdi, %r8
    andq        $3, %r8

    /* if no full vector blocks, skip to reduction */
    testq       %rax, %rax
    je          .Lreduce

.Lvec_loop:
    vmovupd     (%rsi), %ymm1          /* x[i..i+3]               */
    vmulpd      (%rdx), %ymm1, %ymm1   /* x[i..i+3] * y[i..i+3]   */
    vaddpd      %ymm1, %ymm0, %ymm0    /* accumulate              */
    addq        $32, %rsi              /* advance x by 4 doubles  */
    addq        $32, %rdx              /* advance y by 4 doubles  */
    subq        $4, %rax
    jne         .Lvec_loop

.Lreduce:
    /* horizontal sum of the 4 lanes */
    vextractf128 $1, %ymm0, %xmm1       /* xmm1 = lanes 2,3        */
    vaddpd      %xmm1, %xmm0, %xmm0    /* lane0 += lane2, lane1 += lane3 */
    vpermilpd   $1, %xmm0, %xmm1       /* xmm1 = lane1 value      */
    vaddsd      %xmm1, %xmm0, %xmm0    /* total in xmm0           */

    /* clear upper halves of ymm registers before legacy SSE code */
    vzeroupper

.Ltail:
    testq       %r8, %r8
    je          .Ldone
    movsd       (%rsi), %xmm1
    mulsd       (%rdx), %xmm1
    addsd       %xmm1, %xmm0
    addq        $8, %rsi
    addq        $8, %rdx
    subq        $1, %r8
    jne         .Ltail

.Ldone:
    ret
    .size   dot, .-dot
