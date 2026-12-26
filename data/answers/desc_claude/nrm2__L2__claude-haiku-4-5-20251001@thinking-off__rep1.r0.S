.globl nrm2
.type nrm2, @function

/*
 * double nrm2(long n, const double *x)
 * 
 * Compute the Euclidean norm ||x||_2 = sqrt(sum of x[i]^2)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of elements)
 *   rsi = x (pointer to array of doubles)
 * 
 * Return value in xmm0 (double)
 */

nrm2:
    push %rbp
    mov %rsp, %rbp
    
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .return_zero
    
    /* Initialize sum of squares to 0 */
    xorpd %xmm0, %xmm0        /* xmm0 will accumulate sum of squares */
    xorpd %xmm1, %xmm1        /* xmm1 for additional accumulation (AVX2 unroll) */
    
    /* Check if we can use AVX2 (4 doubles at a time) */
    mov %rdi, %rax            /* rax = n */
    cmp $3, %rax
    jle .scalar_loop_start
    
.avx2_loop:
    /* Process 4 doubles at a time using AVX2 */
    cmp $3, %rax
    jle .avx2_cleanup
    
    /* Load 4 doubles: xmm2 = x[i:i+2], xmm3 = x[i+2:i+4] */
    vmovapd (%rsi), %ymm2     /* Load 4 doubles into ymm2 */
    
    /* Multiply by themselves: ymm2 = x * x */
    vmulpd %ymm2, %ymm2, %ymm2
    
    /* Add to accumulator */
    vaddpd %ymm2, %ymm0, %ymm0
    
    /* Move to next 4 elements */
    add $32, %rsi             /* 4 doubles * 8 bytes = 32 bytes */
    sub $4, %rax
    jmp .avx2_loop
    
.avx2_cleanup:
    /* Extract lower 128 bits of ymm0 and add upper 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    
    /* Handle remaining elements (0-3) */
.scalar_loop_start:
    test %rax, %rax
    jz .compute_sqrt
    
.scalar_loop:
    /* Load one double */
    movsd (%rsi), %xmm1
    
    /* Square it */
    mulsd %xmm1, %xmm1
    
    /* Add to sum */
    addsd %xmm1, %xmm0
    
    /* Move to next element */
    add $8, %rsi
    dec %rax
    jnz .scalar_loop
    
.compute_sqrt:
    /* Convert xmm0 to scalar if needed and compute sqrt */
    sqrtsd %xmm0, %xmm0
    
    jmp .done
    
.return_zero:
    xorpd %xmm0, %xmm0
    
.done:
    pop %rbp
    ret
