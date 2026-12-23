/* nrm2: compute Euclidean norm of a vector */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* rdi = n, rsi = x */
    vxorpd %ymm0, %ymm0, %ymm0      /* accumulator = 0 */

    /* vector loop count: rax = n & -4 */
    movq %rdi, %rax
    andq $-4, %rax                  /* rax = (n / 4) * 4 */

    xorq %rcx, %rcx                 /* i = 0 */

    /* Vector loop: process 4 doubles at a time */
    cmpq %rcx, %rax
    jle  .Lscalar_start

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] */
    vmulpd %ymm1, %ymm1, %ymm1      /* square */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */
    addq $4, %rcx
    cmpq %rcx, %rax
    jg   .Lvector_loop

.Lscalar_start:
    /* horizontal add of ymm0: reduce to low lane */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      /* low + high 128 */
    vmovddup %xmm0, %xmm1           /* duplicate low to high? We'll do explicit shuffle */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* lane1 = xmm0[1] */
    vaddsd %xmm1, %xmm0, %xmm0      /* low + second */

    /* scalar tail loop: i from rax to n-1 */
    cmpq %rdi, %rcx
    jge  .Lsqrt

.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %rdi, %rcx
    jl   .Lscalar_loop

.Lsqrt:
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
