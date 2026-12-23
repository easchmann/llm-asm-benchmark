.globl dot
.type dot, @function

/*
 * Compute dot product of two vectors
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of elements)
 *   rsi = x (pointer to first vector)
 *   rdx = y (pointer to second vector)
 * Return value:
 *   xmm0 = dot product (double)
 */

dot:
    pushq %rbp
    movq %rsp, %rbp
    
    /* Handle n <= 0 (shouldn't happen per spec, but be safe) */
    cmpq $0, %rdi
    jle .L_zero
    
    /* Initialize result to zero */
    xorpd %xmm0, %xmm0
    
    /* Check if we can use AVX2 (4 doubles at a time) */
    cmpq $4, %rdi
    jl .L_scalar_remainder
    
    /* Use AVX2 for vectorized computation */
    vxorpd %ymm0, %ymm0, %ymm0  /* result accumulator */
    movq %rdi, %rax              /* rax = n */
    andq $-4, %rax               /* rax = (n / 4) * 4 */
    xorq %rcx, %rcx              /* rcx = loop counter */
    
.L_avx2_loop:
    cmpq %rcx, %rax
    jle .L_avx2_done
    
    /* Load 4 doubles from x and y */
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    /* Multiply and accumulate */
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %rcx
    jmp .L_avx2_loop
    
.L_avx2_done:
    /* Reduce the 4 accumulated values to a single double */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    /* Horizontal sum of xmm0 (2 doubles) */
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    /* Handle remaining elements (n % 4) */
    cmpq %rcx, %rdi
    jle .L_done
    
.L_scalar_remainder:
    movq %rdi, %rax
    andq $3, %rax               /* rax = n % 4 */
    xorq %rcx, %rcx
    
    /* If we haven't processed anything yet, use rcx from loop */
    testq %rcx, %rcx
    jnz .L_scalar_loop_start
    
    /* Move rdi-n processed elements count to rcx */
    movq %rdi, %rcx
    subq %rax, %rcx
    
.L_scalar_loop_start:
    cmpq %rcx, %rdi
    jle .L_done
    
    /* Load one double from each vector */
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .L_scalar_loop_start
    
.L_zero:
    xorpd %xmm0, %xmm0
    
.L_done:
    vzeroupper
    popq %rbp
    ret
