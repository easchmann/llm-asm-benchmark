    .text
    .globl  nrm2
    .type   nrm2, @function

/* double nrm2(long n, const double *x)
 *   rdi = n, rsi = x, result returned in xmm0
 * Clobbers: rax, rcx, xmm1, ymm0, ymm1 (all caller-saved) */
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = accumulator of squares = 0 */

    movq    %rdi, %rax
    andq    $-4, %rax               /* rax = n & -4 (vector loop bound) */
    xorl    %ecx, %ecx              /* rcx = i = 0 */

    /* Vector loop: process 4 doubles per iteration */
.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] (unaligned ok) */
    vmulpd  %ymm1, %ymm1, %ymm1     /* square each lane */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $4, %rcx
    jmp     .Lvec_loop

    /* Horizontal reduction of ymm0 into low lane of xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* low lane: s0+s2, high lane: s1+s3 */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low lane: s0+s1+s2+s3 */

    /* Scalar loop: handle remaining elements (n & 3 tail, or all if n < 4) */
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1    /* load x[i] */
    vmulsd  %xmm1, %xmm1, %xmm1     /* square it */
    vaddsd  %xmm1, %xmm0, %xmm0     /* accumulate */
    incq    %rcx
    jmp     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     /* xmm0 = sqrt(sum of squares) */
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
