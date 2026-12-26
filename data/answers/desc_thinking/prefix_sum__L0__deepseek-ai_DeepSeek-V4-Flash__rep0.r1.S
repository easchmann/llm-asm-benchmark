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
    
    /* Check if we can use vectorization for arrays >= 8 elements */
    cmpq $8, %rdi
    jl .scalar_loop
    
    /* Zero out the vector running sum */
    vpxor %ymm0, %ymm0, %ymm0  /* running sum vector = 0 */
    xorl %ecx, %ecx            /* i = 0 */
    
.vector_loop:
    /* Process 4 elements at a time (still need at least 4 left) */
    cmpq $4, %rdi
    jl .vector_done
    
    /* Load 4 longs from a[i..i+3] */
    vmovdqu (%rsi,%rcx,8), %ymm1
    
    /* In-lane prefix sum: each 128-bit lane has 2 longs */
    vpslldq $8, %ymm1, %ymm2       /* shift within each 128-bit lane */
    vpaddq %ymm2, %ymm1, %ymm1     /* now low half gets sum of pairs */
    
    /* Now combine the two 128-bit lanes into a full 4-element prefix */
    vperm2i128 $0x21, %ymm1, %ymm1, %ymm2  /* high 128 bits of ymm1 in low lane */
    vpslldq $16, %ymm2, %ymm2              /* shift by 2 longs */
    vpaddq %ymm2, %ymm1, %ymm1             /* now full 4-element prefix within vector */
    
    /* Add the running sum from previous iterations (broadcast to all lanes) */
    vpaddq %ymm0, %ymm1, %ymm1
    
    /* Store result */
    vmovdqu %ymm1, (%rdx,%rcx,8)
    
    /* Update running sum: take the last element (index 3) and broadcast it */
    vpermq $0x93, %ymm1, %ymm2      /* extract element 3 into all lanes */
    vpxor %ymm0, %ymm0, %ymm0       /* clear ymm0 */
    vpblendd $0x01, %ymm2, %ymm0, %ymm0   /* keep only lane 0 = last element */
    vpermq $0x00, %ymm0, %ymm0      /* broadcast it to all 4 lanes */
    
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
