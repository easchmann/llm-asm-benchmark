/* dot - x86-64 AVX implementation of dot product */
    .globl dot
    .type dot, @function
dot:
    /* rdi = n, rsi = x, rdx = y */
    /* Use AVX 256-bit vectors for the main loop */
    
    /* Compute n & -4 for the vectorized portion */
    mov     rax, rdi
    and     rax, -4          /* rax = largest multiple of 4 <= n */
    
    /* Initialize accumulator */
    vpxor   ymm0, ymm0, ymm0
    
    /* Pointer setup: use rsi for x, rdx for y */
    /* We'll iterate with indices */
    mov     rcx, rax          /* rcx = number of elements in vector part */
    
    /* Vector loop: process 4 doubles at a time */
    /* i is implicit via pointers */
    
    /* Set up: we'll use r8 as counter if needed, but let's use a simple loop */
    /* Actually, let's just iterate with pointers */
    
    /* Vector loop */
    .Lvec_loop:
        cmp     rax, 0
        jle     .Lvec_done
        /* Load 4 doubles from x (rsi) and y (rdx) */
        /* Use aligned loads if we know alignment, but pointers may be unaligned */
        /* Use unaligned loads */
        vmovupd ymm1, [rsi]
        vmulpd  ymm1, ymm1, [rdx]
        vaddpd  ymm0, ymm0, ymm1
        add     rsi, 32       /* advance x by 4 doubles = 32 bytes */
        add     rdx, 32       /* advance y by 4 doubles = 32 bytes */
        sub     rax, 4        /* decrement counter by 4 */
        jmp     .Lvec_loop
    .Lvec_done:
    
    /* Now reduce ymm0 to a scalar in xmm0 */
    /* ymm0 contains [sum0, sum1, sum2, sum3] where each sum is partial */
    /* Add upper 128 bits to lower 128 bits */
    vextractf128 xmm1, ymm0, 1
    addpd    xmm0, xmm0, xmm1
    
    /* Now xmm0 has [sum0+sum2, sum1+sum3] */
    /* We need to add the two doubles in xmm0 */
    /* Shuffle to get the upper double to a separate register */
    movhlps  xmm1, xmm0      /* xmm1 = upper double of xmm0 */
    addsd    xmm0, xmm1
    
    /* Now handle the scalar remainder: n - (n & -4) elements left */
    mov     rax, rdi
    and     rax, 3            /* rax = n % 4, the number of remaining scalar elements */
    
    /* rsi and rdx now point to x[n&-4] and y[n&-4] respectively */
    .Lscalar_loop:
        test    rax, rax
        jle     .Ldone
        movsd   xmm1, [rsi]
        mulsd   xmm1, [rdx]
        addsd   xmm0, xmm1
        add     rsi, 8
        add     rdx, 8
        dec     rax
        jmp     .Lscalar_loop
    .Ldone:
    
    vzeroupper
    ret
    .size dot, .-dot
