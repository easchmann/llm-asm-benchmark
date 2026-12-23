/* prefix_sum: computes prefix sums of an array of long integers */
.globl prefix_sum
prefix_sum:
    /* System V calling convention:
       rdi = n (long)
       rsi = a (const long *)
       rdx = out (long *)
    */
    
    test %rdi, %rdi
    jle .done                  /* if n <= 0, return */
    
    xorl %eax, %eax            /* s = 0 */
    
    /* Check if we can use vectorization for large arrays */
    cmpq $8, %rdi
    jl .scalar_loop
    
    /* Vectorized loop processing 4 elements at a time */
    xorl %ecx, %ecx            /* i = 0 */
    vpxor %ymm0, %ymm0, %ymm0  /* running sum vector = 0 */
    
.vector_loop:
    /* Process 4 elements */
    cmpq $4, %rdi
    jl .vector_done
    
    vmovdqu (%rsi,%rcx,8), %ymm1   /* load 4 longs from a[i..i+3] */
    
    /* Compute prefix sum within the vector */
    vpslldq $8, %ymm1, %ymm2       /* shift left by 1 element */
    vpaddq %ymm2, %ymm1, %ymm1     /* now element contains sum of itself + previous */
    vpslldq $16, %ymm1, %ymm2      /* shift by 2 elements */
    vpaddq %ymm2, %ymm1, %ymm1     /* now element contains sum of itself + previous 2 */
    
    /* Add the running sum from previous iterations */
    vpaddq %ymm0, %ymm1, %ymm1
    
    /* Store result */
    vmovdqu %ymm1, (%rdx,%rcx,8)
    
    /* Update running sum to the last element of this block */
    vpermq $0x93, %ymm1, %ymm2      /* broadcast last element */
    vpaddq %ymm2, %ymm0, %ymm0
    
    addq $4, %rcx
    subq $4, %rdi
    jmp .vector_loop
    
.vector_done:
    /* Handle remaining elements (0-3) */
    testq %rdi, %rdi
    jle .done
    
.scalar_loop:
    /* Scalar loop for small arrays or remaining elements */
    movq (%rsi,%rcx,8), %r8
    addq %rax, %r8
    movq %r8, (%rdx,%rcx,8)
    movq %r8, %rax              /* update running sum */
    
    incq %rcx
    decq %rdi
    jnz .scalar_loop
    
.done:
    ret
