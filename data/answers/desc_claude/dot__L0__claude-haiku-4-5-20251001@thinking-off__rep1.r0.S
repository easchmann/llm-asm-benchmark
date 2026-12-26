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
    /* Handle n < 1 (shouldn't happen per spec, but be safe) */
    test rdi, rdi
    jle .L_return_zero
    
    /* Initialize accumulator to 0.0 */
    xorpd xmm0, xmm0        /* xmm0 = 0.0 */
    
    /* Check if we can use AVX2 (256-bit operations) */
    /* We'll process 4 doubles at a time with AVX2 if possible */
    
    mov rax, rdi            /* rax = n */
    cmp rax, 4
    jl .L_scalar_loop       /* If n < 4, use scalar loop */
    
    /* Initialize AVX2 accumulators */
    vpxor xmm1, xmm1, xmm1  /* xmm1 = 0.0 for AVX2 accumulation */
    
    /* Process 4 elements at a time */
    mov rcx, rax
    shr rcx, 2              /* rcx = n / 4 */
    xor r8, r8              /* r8 = index counter */
    
.L_avx2_loop:
    /* Load 4 doubles from x and y */
    vmovupd ymm2, [rsi + r8*8]     /* ymm2 = x[i:i+3] */
    vmovupd ymm3, [rdx + r8*8]     /* ymm3 = y[i:i+3] */
    
    /* Multiply and accumulate */
    vmulpd ymm2, ymm2, ymm3        /* ymm2 = x[i:i+3] * y[i:i+3] */
    vaddpd ymm1, ymm1, ymm2        /* ymm1 += ymm2 */
    
    add r8, 4               /* Move to next 4 elements */
    dec rcx
    jnz .L_avx2_loop
    
    /* Reduce ymm1 to a scalar in xmm0 */
    /* Extract low 128 bits and high 128 bits, then add */
    vextractf128 xmm2, ymm1, 1     /* xmm2 = high 128 bits of ymm1 */
    vaddpd xmm1, xmm1, xmm2        /* xmm1 = low + high */
    
    /* Horizontal add within xmm1 (2 doubles) */
    vpermilpd xmm2, xmm1, 0x1      /* xmm2 = [xmm1[1], xmm1[0]] */
    vaddpd xmm0, xmm1, xmm2        /* xmm0 = xmm1[0] + xmm1[1] */
    
    /* Handle remaining elements (n % 4) */
    mov rcx, rax
    and rcx, 3              /* rcx = n % 4 */
    jz .L_done
    
    mov rax, r8             /* rax = index after AVX2 processing */
    
.L_scalar_loop:
    cmp rax, rdi
    jge .L_done
    
    /* Load one double from x and y */
    movsd xmm1, [rsi + rax*8]      /* xmm1 = x[i] */
    movsd xmm2, [rdx + rax*8]      /* xmm2 = y[i] */
    
    /* Multiply and add */
    mulsd xmm1, xmm2               /* xmm1 = x[i] * y[i] */
    addsd xmm0, xmm1               /* xmm0 += xmm1 */
    
    inc rax
    jmp .L_scalar_loop
    
.L_return_zero:
    xorpd xmm0, xmm0       /* xmm0 = 0.0 */
    
.L_done:
    vzeroupper             /* Clear upper halves of YMM registers for safety */
    ret

.size dot, .-dot
