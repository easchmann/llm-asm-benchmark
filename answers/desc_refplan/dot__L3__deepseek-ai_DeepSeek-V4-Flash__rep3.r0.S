/* dot product: dot(long n, const double *x, const double *y) */
    .text
    .globl dot
    .type dot, @function

dot:
    /* System V: n in rdi, x in rsi, y in rdx */
    vxorpd %ymm0, %ymm0, %ymm0        /* accumulator = 0.0 */

    /* Vector loop: process groups of 4 */
    movq    %rdi, %rax
    andq    $-4, %rax                 /* rax = n & ~3 (multiple of 4) */
    xorl    %ecx, %ecx                /* i = 0 */
    testq   %rax, %rax
    jz      .Lscalar                  /* if no vector blocks, skip */

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1      /* load x[i..i+3] */
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector

    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1     /* upper 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add upper and lower halves */
    vunpckhpd %xmm0, %xmm0, %xmm1     /* high lane of xmm0 -> xmm1 */
    vaddsd  %xmm1, %xmm0, %xmm0       /* add high to low lane */

.Lscalar:
    /* Scalar loop for remaining elements */
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
