    .text
    .globl  dot
    .type   dot, @function

/* 
 * double dot(long n, const double *x, const double *y)
 *   rdi = n
 *   rsi = x
 *   rdx = y
 */
dot:
    xorl    %eax, %eax              /* i = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0    /* accumulator = 0.0 */

    /* Check if n >= 4 for vectorized loop */
    cmpq    $4, %rdi
    jl      .Lscalar_only

    /* Vectorized loop: process 4 doubles per iteration */
    vxorpd  %ymm0, %ymm0, %ymm0    /* vector accumulator = 0.0 */
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1    /* load x[i..i+3] */
    vmovupd (%rdx,%rax,8), %ymm2    /* load y[i..i+3] */
    vmulpd  %ymm2, %ymm1, %ymm1    /* x[i..i+3] * y[i..i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate */
    addq    $4, %rax
    cmpq    %rdi, %rax
    jl      .Lvector_loop

    /* Reduce the 4 accumulators in ymm0 to a scalar */
    vextractf128 $1, %ymm0, %xmm1  /* extract upper 2 doubles */
    vaddpd  %xmm1, %xmm0, %xmm0    /* add to lower */
    vhaddpd %xmm0, %xmm0, %xmm0    /* horizontal add: [sum, sum] */

    /* Check if there are remaining elements */
    movq    %rax, %rcx              /* rcx = i (already processed) */
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* scalar loop for remaining elements */
.Lscalar_remainder:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_remainder

.Ldone:
    vzeroupper                      /* clear upper YMM state */
    ret

.Lscalar_only:
    /* Simple scalar loop for n < 4 */
    xorl    %ecx, %ecx              /* i = 0 */
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop
    ret

    .size   dot, .-dot
