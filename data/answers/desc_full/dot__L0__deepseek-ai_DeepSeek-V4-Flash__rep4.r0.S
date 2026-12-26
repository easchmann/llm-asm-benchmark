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
    xor     eax, eax                /* i = 0 */
    vxorpd  ymm0, ymm0, ymm0        /* accumulator = 0.0 */

    /* Check if n >= 4 for vectorized loop */
    cmp     rdi, 4
    jl      .Lscalar_loop

    /* Vectorized loop: process 4 doubles per iteration */
.Lvector_loop:
    vmovupd ymm1, [rsi + rax*8]     /* load x[i..i+3] */
    vmovupd ymm2, [rdx + rax*8]     /* load y[i..i+3] */
    vmulpd  ymm1, ymm1, ymm2        /* x[i..i+3] * y[i..i+3] */
    vaddpd  ymm0, ymm0, ymm1        /* accumulate */
    add     rax, 4
    cmp     rax, rdi
    jle     .Lvector_loop

    /* Reduce the 4 accumulators in ymm0 to a scalar */
    vextractf128 xmm1, ymm0, 1      /* extract upper 2 doubles */
    vaddpd  xmm0, xmm0, xmm1        /* add to lower */
    vhaddpd xmm0, xmm0, xmm0        /* horizontal add: [sum, sum] */

    /* If n%4 != 0, process remaining elements */
    mov     rax, rdi
    and     rax, -4                 /* rax = (n & ~3) */
    cmp     rax, rdi
    je      .Ldone                  /* n divisible by 4 */

.Lscalar_loop:
    /* scalar loop for remaining 1-3 elements */
    vxorpd  xmm1, xmm1, xmm1
    mov     rcx, rax                /* start index for scalar loop */
.Lscalar_body:
    vmovsd  xmm2, [rsi + rcx*8]
    vmulsd  xmm2, xmm2, [rdx + rcx*8]
    vaddsd  xmm1, xmm1, xmm2
    inc     rcx
    cmp     rcx, rdi
    jl      .Lscalar_body

    /* add scalar remainder to vector result */
    vaddsd  xmm0, xmm0, xmm1

.Ldone:
    vzeroupper                      /* clear upper YMM state */
    ret

    .size   dot, .-dot
