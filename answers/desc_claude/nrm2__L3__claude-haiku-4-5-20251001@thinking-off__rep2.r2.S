/*
 * double nrm2(long n, const double *x)
 * 
 * Computes the Euclidean norm of a vector: sqrt(sum(x[i]^2))
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of elements)
 *   rsi = x (pointer to array of doubles)
 * 
 * Return value in xmm0 (double precision)
 */

.globl nrm2
.type nrm2, @function
nrm2:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .Lreturn_zero
    
    /* Initialize sum of squares accumulator to zero */
    vxorpd %ymm0, %ymm0, %ymm0    /* ymm0 = 0.0 (will hold sum of squares) */
    vxorpd %ymm1, %ymm1, %ymm1    /* ymm1 = 0.0 (alternative accumulator) */
    
    /* Process 8 doubles at a time using AVX2 (two ymm registers) */
    mov %rdi, %rcx
    shr $3, %rcx                   /* rcx = n / 8 (number of 8-element chunks) */
    test %rcx, %rcx
    jz .Lprocess_remainder
    
.Lloop_avx2:
    /* Load 4 doubles from x into ymm2 */
    vmovupd (%rsi), %ymm2          /* ymm2 = [x[0], x[1], x[2], x[3]] */
    
    /* Multiply by themselves and accumulate into ymm0 */
    vmulpd %ymm2, %ymm2, %ymm2     /* ymm2 = [x[0]^2, x[1]^2, x[2]^2, x[3]^2] */
    vaddpd %ymm2, %ymm0, %ymm0     /* ymm0 += ymm2 */
    
    /* Load 4 more doubles from x into ymm2 */
    vmovupd 32(%rsi), %ymm2        /* ymm2 = [x[4], x[5], x[6], x[7]] */
    
    /* Multiply by themselves and accumulate into ymm1 */
    vmulpd %ymm2, %ymm2, %ymm2     /* ymm2 = [x[4]^2, x[5]^2, x[6]^2, x[7]^2] */
    vaddpd %ymm2, %ymm1, %ymm1     /* ymm1 += ymm2 */
    
    /* Move to next 8 elements */
    add $64, %rsi                  /* rsi += 8 * 8 bytes */
    dec %rcx
    jnz .Lloop_avx2
    
    /* Combine the two accumulators */
    vaddpd %ymm1, %ymm0, %ymm0
    
.Lprocess_remainder:
    /* Handle remaining elements (0-7) */
    mov %rdi, %rcx
    and $7, %rcx                   /* rcx = n % 8 */
    test %rcx, %rcx
    jz .Lfinish_sum
    
    /* Process remaining doubles one by one */
    cmp $4, %rcx
    jl .Lprocess_small_remainder
    
    /* Process 4 at a time if we have at least 4 remaining */
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %rsi
    sub $4, %rcx
    
.Lprocess_small_remainder:
    /* Process remaining 0-3 elements */
    test %rcx, %rcx
    jz .Lfinish_sum
    
.Lprocess_one:
    movsd (%rsi), %xmm2            /* xmm2 = x[i] */
    mulsd %xmm2, %xmm2             /* xmm2 = x[i]^2 */
    addsd %xmm2, %xmm0             /* add to lower 64 bits of xmm0 */
    add $8, %rsi
    dec %rcx
    jnz .Lprocess_one
    
.Lfinish_sum:
    /* Sum all elements in ymm0 to xmm0 */
    /* ymm0 = [sum0, sum1, sum2, sum3] */
    vextractf128 $1, %ymm0, %xmm1  /* xmm1 = [sum2, sum3] */
    vaddpd %xmm1, %xmm0, %xmm0     /* xmm0 = [sum0+sum2, sum1+sum3] */
    vhaddpd %xmm0, %xmm0, %xmm0    /* xmm0 = [sum0+sum2+sum1+sum3, ...] */
    
    /* Take square root */
    vsqrtsd %xmm0, %xmm0, %xmm0    /* xmm0 = sqrt(sum) */
    
    vzeroupper                      /* Clear upper 128 bits of ymm registers */
    ret
    
.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
