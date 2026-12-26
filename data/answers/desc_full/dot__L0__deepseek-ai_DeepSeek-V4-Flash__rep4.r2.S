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
    vxorpd  %ymm0, %ymm0, %ymm0    /* accumulator = 0.0 */

    /* Check if n >= 4 for vectorized loop */
    cmpq    $4, %rdi
    jl      .Lscalar_setup

    /* Vectorized loop: process 4 doubles per iteration */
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

    /* If n%4 != 0, process remaining elements */
    movq    %rdi, %rax
    andq    $-4, %rax              /* rax = (n & ~3) */
    cmpq    %rdi, %rax
    je      .Ldone                  /* n divisible by 4 */

    /* scalar loop for remaining 1-3 elements */
    vxorpd  %xmm1, %xmm1, %xmm1    /* scalar accumulator = 0.0 */
    movq    %rax, %rcx              /* start index for scalar loop */
.Lscalar_body:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  (%rdx,%rcx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_body

    /* add scalar remainder to vector result */
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldone:
    vzeroupper                      /* clear upper YMM state */
    ret

.Lscalar_setup:
    vxorpd  %xmm0, %xmm0, %xmm0    /* accumulator = 0.0 */
    xorl    %eax, %eax              /* i = 0 */
    jmp     .Lscalar_body_check

.Lscalar_body_check:
    cmpq    %rdi, %rax
    jl      .Lscalar_body
    jmp     .Ldone

    .size   dot, .-dot
