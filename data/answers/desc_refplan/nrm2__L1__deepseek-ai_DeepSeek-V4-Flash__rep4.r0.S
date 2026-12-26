/* nrm2: compute the Euclidean norm of a vector */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* System V calling convention:
       rdi = n, rsi = x
       return in xmm0 */

    /* Clear the vector accumulator */
    vxorpd %ymm0, %ymm0, %ymm0

    /* Prepare vector loop bound: n & ~3 */
    movq %rdi, %rax
    andq $-4, %rax          /* rax = number of elements for vector loop */

    xorl %ecx, %ecx         /* i = 0 */

    /* Vector loop: process 4 elements at a time */
    testq %rax, %rax
    jz   .Lscalar_loop      /* If n < 4, skip vector loop */

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] (32 bytes) */
    vmulpd %ymm1, %ymm1, %ymm1      /* ymm1 = x*x */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */
    addq $4, %rcx
    cmpq %rax, %rcx
    jl   .Lvector_loop

    /* Reduce ymm0 to a single scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper 128 bits */
    vaddpd %xmm1, %xmm0, %xmm0      /* xmm0 = low 128 + high 128 */
    vmovddup %xmm0, %xmm1           /* xmm1 = [a0, a0]?? Actually duplicates lane0 */
    /* Better: use haddpd manually: */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = xmm0[0]+xmm0[1] */
    /* After that, xmm0 low lane holds the sum of all four squares */

.Lscalar_loop:
    /* Scalar tail loop: i from rcx to n-1 */
    cmpq %rdi, %rcx
    jge  .Lcompute_sqrt

.Lscalar_one:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %rdi, %rcx
    jl   .Lscalar_one

.Lcompute_sqrt:
    /* Take square root of scalar result */
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
