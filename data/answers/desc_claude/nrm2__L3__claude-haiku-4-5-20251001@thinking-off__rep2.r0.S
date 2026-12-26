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
    vxorpd %ymm1, %ymm1, %ymm1    /* ymm1 = 0.0 (second accumulator for unrolling) */
    
    /* Process 4 doubles at a time using AVX2 (256-bit = 4 doubles) */
    mov %rdi, %rcx
    shr $2, %rcx                   /* rcx = n / 4 (number of 4-element chunks) */
    test %rcx, %rcx
    jz .Lprocess_remainder
    
.Lloop_avx2:
    /* Load 4 doubles from x */
    vmovupd (%rsi), %ymm2          /* ymm2 = [x[0], x[1], x[2], x[3]] */
    
    /* Multiply by themselves and accumulate */
    vmulpd %ymm2, %ymm2, %ymm2     /* ymm2 = [x[0]^2, x[1]^2, x[2]^2, x[3]^2] */
    vaddpd %ymm2, %ymm0, %ymm0     /* ymm0 += ymm2 */
    
    /* Move to next 4 elements */
    add $32, %rsi                  /* rsi += 4 * 8 bytes */
    dec %rcx
    jnz .Lloop_avx2
    
.Lprocess_remainder:
    /* Handle remaining elements (0-3) */
    mov %rdi, %rcx
    and $3, %rcx                   /* rcx = n % 4 */
    test %rcx, %rcx
    jz .Lfinish_sum
    
    /* Process up to 3 remaining doubles */
    cmp $1, %rcx
    jl .Lfinish_sum
    
    /* Load and square remaining elements one by one */
    movsd (%rsi), %xmm2            /* xmm2 = x[i] */
    mulsd %xmm2, %xmm2             /* xmm2 = x[i]^2 */
    cvtsd2pd %xmm2, %ymm2          /* convert to use with vaddpd */
    vaddpd %ymm2, %ymm0, %ymm0
    add $8, %rsi
    dec %rcx
    
    cmp $1, %rcx
    jl .Lfinish_sum
    
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    cvtsd2pd %xmm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $8, %rsi
    dec %rcx
    
    cmp $1, %rcx
    jl .Lfinish_sum
    
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    cvtsd2pd %xmm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
.Lfinish_sum:
    /* Sum all elements in ymm0 */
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
