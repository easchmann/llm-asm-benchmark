/* double nrm2(long n, const double *x)
 *
 * n   in rdi
 * x   in rsi
 * returns sqrt(sum_{i=0}^{n-1} x[i]^2) in xmm0
 *
 * Registers used (all caller-saved):
 *   rcx  = element index i
 *   rax  = n & -4  (end of the 4-wide vector part)
 *   ymm0 = vector accumulator of squares
 *   ymm1 = temporary (vector)
 *   xmm1 = temporary (scalar / reduction)
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* ymm0 = (0,0,0,0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* rax = n rounded down to a multiple of 4 */
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %ecx, %ecx              /* i = 0 */

    /* --- vector part: 4 doubles per iteration --- */
    .p2align 4
.Lvec:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    /* x[i..i+3] (unaligned load) */
    vmulpd  %ymm1, %ymm1, %ymm1     /* square each lane */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $4, %rcx
    jmp     .Lvec

    /* --- reduce the four lanes of ymm0 into the low lane of xmm0 --- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high two lanes */
    vaddpd  %xmm1, %xmm0, %xmm0     /* fold onto low two lanes */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1.low = xmm0.high */
    vaddsd  %xmm1, %xmm0, %xmm0     /* fold onto low lane */

    /* --- scalar tail: n % 4 remaining elements --- */
    .p2align 4
.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1    /* x[i] */
    vmulsd  %xmm1, %xmm1, %xmm1     /* x[i]^2 */
    vaddsd  %xmm1, %xmm0, %xmm0     /* accumulate */
    addq    $1, %rcx
    jmp     .Lscalar

    /* --- sqrt of the total, return in xmm0 --- */
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
