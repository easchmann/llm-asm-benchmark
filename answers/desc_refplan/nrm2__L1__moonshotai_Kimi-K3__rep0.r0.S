    .text
    .globl  nrm2
    .type   nrm2, @function

/* double nrm2(long n, const double *x)
 *   rdi = n, rsi = x
 *   returns sqrt(sum_{i=0}^{n-1} x[i]*x[i]) in xmm0
 */
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 4-lane accumulator of squares, all 0.0
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4 : number of elements handled vectorized
    xorl    %ecx, %ecx              # rcx = i = 0

    /* vector loop: process 4 doubles per iteration while i < (n & -4) */
.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd  %ymm1, %ymm1, %ymm1     # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    jmp     .Lvec_loop

    /* horizontal reduction of ymm0 into the low lane of xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0     # lanes: [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 low lane = old lane 1
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 low = a0+a1+a2+a3

    /* scalar tail loop: process remaining elements while i < n */
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1     # square it
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    incq    %rcx
    jmp     .Lscalar_loop

    /* result = sqrt(s), low lane of xmm0 */
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
