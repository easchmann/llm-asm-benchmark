/* nrm2: Euclidean norm of a double vector */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* 
       Arguments:
         rdi = n (long)
         rsi = x (const double*)

       Returns:
         xmm0 = sqrt(sum(x[i]^2))
    */

    /* If n is small (< 4), handle scalar */
    cmp $4, %rdi
    jl  .Lscalar

    /* Vectorized path: process 4 doubles per iteration */
    vxorpd %ymm0, %ymm0, %ymm0      /* zero accumulator (4 doubles) */

    /* Main loop: while n >= 4 */
    xor %rax, %rax                  /* i = 0 */
.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1    /* load 4 doubles */
    vmulpd %ymm1, %ymm1, %ymm1      /* square each */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */

    add $4, %rax                    /* i += 4 */
    sub $4, %rdi                    /* n -= 4 */
    cmp $4, %rdi
    jge .Lloop

    /* Reduce ymm0: sum 4 lanes into 1 */
    vextractf128 $1, %ymm0, %xmm1   /* high 2 doubles to xmm1 */
    vaddpd %xmm1, %xmm0, %xmm0      /* xmm0 = low2 + high2 */
    vpermilpd $1, %xmm0, %xmm1      /* swap low/high */
    vaddsd %xmm1, %xmm0, %xmm0      /* xmm0 = sum of all 4 */

    /* Handle remainder (n may be 0..3) */
    test %rdi, %rdi
    jz  .Ldone

    /* Scalar tail */
.Lscalar:
    vxorpd %xmm0, %xmm0, %xmm0      /* accumulator = 0 */
    xor %rax, %rax
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    /* Take square root */
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
