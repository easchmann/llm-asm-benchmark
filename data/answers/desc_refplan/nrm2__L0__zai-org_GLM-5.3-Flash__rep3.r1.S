/* double nrm2(long n, const double *x)                                      */
/* System V AMD64: n in rdi, x in rsi, result in xmm0.                       */
/* Uses AVX (256-bit). No AVX-512, no external calls.                        */

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    /* ymm0 = vector accumulator of squares */
    vpxor   %ymm0, %ymm0, %ymm0

    /* rax = n & -4  (count of elements handled by the vector loop) */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* rcx = i = 0 */
    xorl    %ecx, %ecx

    /* if i >= rax, skip vector loop entirely (n < 4) */
    cmpq    %rax, %rcx
    jge     .Lreduce

    .p2align 4
.Lvec:
    /* load x[i..i+3], square each element, accumulate */
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec

.Lreduce:
    /* reduce 4 lanes of ymm0 into the low lane of xmm0 */
    vextractf128 $1, %ymm0, %xmm1      /* high 128 bits -> xmm1      */
    vaddpd  %xmm1, %xmm0, %xmm0        /* lane0+lane2, lane1+lane3   */
    vunpckhpd %xmm0, %xmm0, %xmm1      /* lane1 -> low of xmm1       */
    vaddsd  %xmm1, %xmm0, %xmm0        /* total sum of squares       */

.Ltail:
    /* scalar loop for the remaining (n & 3) elements */
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
