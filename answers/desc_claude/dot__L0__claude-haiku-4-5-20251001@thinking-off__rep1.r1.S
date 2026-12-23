.globl dot
.type dot, @function

/*
 * x86-64 System V ABI calling convention:
 * rdi = n (long)
 * rsi = x (const double *)
 * rdx = y (const double *)
 * Return value in xmm0 (double)
 */

dot:
    /* Initialize accumulator to 0.0 */
    xorpd %xmm0, %xmm0        /* xmm0 = 0.0 */
    
    /* Check if n < 1 */
    testq %rdi, %rdi
    jle .L_done
    
    /* Check if we can use AVX2 (256-bit operations) */
    cmpq $4, %rdi
    jl .L_scalar_loop       /* If n < 4, use scalar loop */
    
    /* Initialize AVX2 accumulator */
    xorpd %xmm1, %xmm1      /* xmm1 = 0.0 */
    
    /* Process 4 elements at a time */
    movq %rdi, %rcx
    shrq $2, %rcx           /* rcx = n / 4 */
    xorq %r8, %r8           /* r8 = index counter */
    
.L_avx2_loop:
    /* Load 4 doubles from x and y */
    vmovupd (%rsi,%r8,8), %ymm2     /* ymm2 = x[i:i+3] */
    vmovupd (%rdx,%r8,8), %ymm3     /* ymm3 = y[i:i+3] */
    
    /* Multiply and accumulate */
    vmulpd %ymm3, %ymm2, %ymm2      /* ymm2 = x[i:i+3] * y[i:i+3] */
    vaddpd %ymm2, %ymm1, %ymm1      /* ymm1 += ymm2 */
    
    addq $4, %r8            /* Move to next 4 elements */
    decq %rcx
    jnz .L_avx2_loop
    
    /* Reduce ymm1 to a scalar in xmm0 */
    /* Extract low 128 bits and high 128 bits, then add */
    vextractf128 $1, %ymm1, %xmm2   /* xmm2 = high 128 bits of ymm1 */
    vaddpd %xmm2, %xmm1, %xmm1      /* xmm1 = low + high */
    
    /* Horizontal add within xmm1 (2 doubles) */
    vpermilpd $0x1, %xmm1, %xmm2    /* xmm2 = [xmm1[1], xmm1[0]] */
    vaddpd %xmm2, %xmm1, %xmm0      /* xmm0 = xmm1[0] + xmm1[1] */
    
    /* Handle remaining elements (n % 4) */
    movq %r8, %rax          /* rax = index after AVX2 processing */
    jmp .L_scalar_check
    
.L_scalar_loop:
    xorq %rax, %rax         /* rax = 0 (index) */
    
.L_scalar_check:
    cmpq %rdi, %rax
    jge .L_done
    
    /* Load one double from x and y */
    movsd (%rsi,%rax,8), %xmm1      /* xmm1 = x[i] */
    movsd (%rdx,%rax,8), %xmm2      /* xmm2 = y[i] */
    
    /* Multiply and add */
    mulsd %xmm2, %xmm1              /* xmm1 = x[i] * y[i] */
    addsd %xmm1, %xmm0              /* xmm0 += xmm1 */
    
    incq %rax
    jmp .L_scalar_check
    
.L_done:
    vzeroupper             /* Clear upper halves of YMM registers for safety */
    ret

.size dot, .-dot
