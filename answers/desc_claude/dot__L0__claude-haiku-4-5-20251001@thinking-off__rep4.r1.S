.globl dot
.type dot, @function

/*
 * x86-64 System V ABI calling convention:
 * rdi = n (number of elements)
 * rsi = x (pointer to first double array)
 * rdx = y (pointer to second double array)
 * Return value in xmm0 (double)
 */

dot:
    /* Initialize accumulator to 0.0 */
    xorpd   %xmm0, %xmm0
    
    /* Check if we can use AVX2 (process 4 doubles at a time) */
    cmp     $4, %rdi
    jl      .L_scalar_loop
    
    /* AVX2 loop: process 4 doubles per iteration */
    xorpd   %xmm1, %xmm1    /* xmm1 will accumulate the horizontal sum */
    mov     %rdi, %rax      /* rax = remaining count */
    shr     $2, %rax        /* rax = number of 4-element iterations */
    
.L_avx2_loop:
    vmovupd (%rsi), %ymm2   /* load 4 doubles from x */
    vmovupd (%rdx), %ymm3   /* load 4 doubles from y */
    vmulpd  %ymm3, %ymm2, %ymm2   /* ymm2 = ymm2 * ymm3 */
    vaddpd  %ymm2, %ymm1, %ymm1   /* ymm1 += products */
    
    add     $32, %rsi       /* x += 4 (4 * 8 bytes) */
    add     $32, %rdx       /* y += 4 (4 * 8 bytes) */
    
    dec     %rax
    jnz     .L_avx2_loop
    
    /* Horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2   /* xmm2 = upper 128 bits (elements 2,3) */
    vaddpd  %xmm2, %xmm1, %xmm1    /* xmm1 = lower + upper */
    /* Now xmm1 has sum of [0+2, 1+3] */
    movapd  %xmm1, %xmm2
    unpckhpd %xmm2, %xmm2          /* xmm2 = [1+3, 1+3] */
    addsd   %xmm2, %xmm1           /* xmm1 = (0+2) + (1+3) */
    addsd   %xmm1, %xmm0           /* add to final accumulator */
    
    /* Check if there are remaining elements (n % 4) */
    and     $3, %rdi
    je      .L_done
    
.L_scalar_loop:
    /* Process remaining elements one at a time */
    movsd   (%rsi), %xmm2   /* load x[i] */
    movsd   (%rdx), %xmm3   /* load y[i] */
    mulsd   %xmm3, %xmm2    /* xmm2 = x[i] * y[i] */
    addsd   %xmm2, %xmm0    /* xmm0 += product */
    
    add     $8, %rsi        /* x++ */
    add     $8, %rdx        /* y++ */
    
    dec     %rdi
    jnz     .L_scalar_loop
    
.L_done:
    vzeroupper              /* Clear upper 128 bits of ymm registers */
    ret
