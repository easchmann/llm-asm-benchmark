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
    
    /* Initialize sum of squares to 0 */
    xorpd %xmm0, %xmm0        /* xmm0 will accumulate sum of squares */
    
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .compute_sqrt
    
    mov %rdi, %rax            /* rax = n (loop counter) */
    
    /* Check if we can use AVX2 (4 doubles at a time) */
    cmp $4, %rax
    jl .scalar_loop_start
    
.avx2_loop:
    /* Process 4 doubles at a time using AVX2 */
    cmp $4, %rax
    jl .avx2_cleanup
    
    /* Load 4 doubles into ymm1 */
    vmovapd (%rsi), %ymm1
    
    /* Multiply by themselves: ymm1 = x * x */
    vmulpd %ymm1, %ymm1, %ymm1
    
    /* Horizontal add within ymm1 and add to xmm0 */
    /* ymm1 has [a, b, c, d], we need to add all to xmm0 */
    /* Extract high 128 bits */
    vextractf128 $1, %ymm1, %xmm2
    
    /* Add low 128 bits to high 128 bits: xmm2 = [a+c, b+d] */
    addpd %xmm1, %xmm2
    
    /* Shuffle to add horizontally: xmm3 = [b+d, a+c] */
    movapd %xmm2, %xmm3
    shufpd $1, %xmm2, %xmm3
    
    /* Add: xmm2 = [a+c+b+d, a+c+b+d] (but we only care about one) */
    addsd %xmm3, %xmm2
    
    /* Add to accumulator */
    addsd %xmm2, %xmm0
    
    /* Move to next 4 elements */
    add $32, %rsi             /* 4 doubles * 8 bytes = 32 bytes */
    sub $4, %rax
    jmp .avx2_loop
    
.avx2_cleanup:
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
    /* Compute sqrt of the sum */
    sqrtsd %xmm0, %xmm0
    
    pop %rbp
    ret
