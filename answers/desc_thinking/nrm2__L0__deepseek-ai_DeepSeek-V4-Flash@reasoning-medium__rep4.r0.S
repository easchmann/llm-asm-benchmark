/* nrm2: compute Euclidean norm of a vector */
.text
.globl nrm2
.type nrm2, @function
nrm2:
    /* rdi = n (long), rsi = pointer to x (const double*) */
    movq %rdi, %rcx           /* rcx = n, loop counter */
    vxorpd %ymm0, %ymm0, %ymm0 /* ymm0 = 0.0 (vector sum) */

    /* Main loop: process 4 doubles at a time */
    cmpq $4, %rcx
    jl  .Lsmall               /* if n < 4, skip vector loop */
.Lloop:
    vmovupd (%rsi), %ymm1     /* load 4 doubles */
    vmulpd %ymm1, %ymm1, %ymm1 /* square each */
    vaddpd %ymm1, %ymm0, %ymm0 /* accumulate */
    addq $32, %rsi            /* advance pointer by 4*8 */
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lloop

.Lsmall:
    /* Handle remaining 0-3 elements */
    vxorpd %xmm2, %xmm2, %xmm2 /* scalar sum = 0.0 */
    testq %rcx, %rcx
    jz   .Ldone_rem
.Lrem:
    vmovsd (%rsi), %xmm3      /* load one double */
    vmulsd %xmm3, %xmm3, %xmm3 /* square it */
    vaddsd %xmm3, %xmm2, %xmm2 /* add to scalar sum */
    addq $8, %rsi
    decq %rcx
    jnz  .Lrem
.Ldone_rem:

    /* Reduce vector sum (4 doubles) to a scalar */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper 128 bits (2 doubles) */
    vaddpd %xmm1, %xmm0, %xmm0      /* xmm0 = (s0+s2, s1+s3) */
    vshufpd $1, %xmm0, %xmm0, %xmm1 /* xmm1 = (s1+s3, s0+s2) */
    vaddpd %xmm1, %xmm0, %xmm0      /* xmm0 = (total, total) */

    /* Add the remainder sum */
    vaddsd %xmm2, %xmm0, %xmm0      /* xmm0[0] = total + rem */

    /* sqrt */
    sqrtsd %xmm0, %xmm0

    vzeroupper                      /* clear upper AVX state */
    ret
.size nrm2, .-nrm2
