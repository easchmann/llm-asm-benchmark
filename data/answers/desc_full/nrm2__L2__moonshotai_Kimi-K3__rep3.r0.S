/* double nrm2(long n, const double *x)
 *
 * Returns sqrt(sum_{i=0}^{n-1} x[i]^2).
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = x
 *   result returned in %xmm0
 *
 * Uses AVX (4 doubles per iteration) with an SSE2-compatible scalar tail.
 * No external functions are called (vsqrtsd performs the square root).
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0      /* ymm0 = running sum of squares (4 lanes) */
    movq    %rdi, %rcx
    andq    $-4, %rcx                /* rcx = n rounded down to multiple of 4 */
    xorl    %eax, %eax               /* eax = i = 0 */

    /* Vector loop: accumulate x[i]^2, four elements per iteration */
.Lvec_loop:
    cmpq    %rax, %rcx
    je      .Lreduce
    vmovupd (%rsi,%rax,8), %ymm1     /* load 4 doubles (unaligned safe) */
    vmulpd  %ymm1, %ymm1, %ymm1      /* square each lane */
    vaddpd  %ymm1, %ymm0, %ymm0      /* accumulate */
    addq    $4, %rax
    jmp     .Lvec_loop

    /* Reduce the 4 lanes of ymm0 to one scalar in xmm0[63:0] */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0      /* fold high half into low half */
    vhaddpd %xmm0, %xmm0, %xmm0      /* xmm0[0] = xmm0[0] + xmm0[1] */

    /* Scalar tail: remaining n % 4 elements */
.Ltail_loop:
    cmpq    %rax, %rdi
    je      .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail_loop

    /* Return sqrt(total) */
.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper                       /* avoid SSE/AVX transition penalties */
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
