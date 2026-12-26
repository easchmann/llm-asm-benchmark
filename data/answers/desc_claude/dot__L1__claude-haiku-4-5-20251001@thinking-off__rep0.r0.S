/* x86-64 assembly implementation of dot product */
.section .text
.globl dot

/* 
 * Function: dot
 * Arguments (System V calling convention):
 *   rdi = n (number of elements)
 *   rsi = x (pointer to double array)
 *   rdx = y (pointer to double array)
 * 
 * Return value:
 *   xmm0 = result (double)
 */
dot:
    /* Handle n = 0 case (though spec says n >= 1) */
    test    %rdi, %rdi
    jle     .L_zero
    
    /* Initialize accumulator to 0.0 */
    xorpd   %xmm0, %xmm0
    
    /* Check if we have enough elements for AVX2 (4 doubles at a time) */
    cmp     $4, %rdi
    jl      .L_scalar_loop
    
    /* Use AVX2 for vectorized processing */
    vxorpd  %ymm0, %ymm0, %ymm0    /* ymm0 = 0 (4 doubles) */
    mov     %rdi, %rax             /* rax = n */
    shr     $2, %rax               /* rax = n / 4 (number of 4-element chunks) */
    
.L_avx2_loop:
    /* Load 4 doubles from x and y */
    vmovupd (%rsi), %ymm1          /* ymm1 = x[i:i+3] */
    vmovupd (%rdx), %ymm2          /* ymm2 = y[i:i+3] */
    
    /* Multiply and accumulate */
    vmulpd  %ymm1, %ymm2, %ymm1    /* ymm1 = x[i:i+3] * y[i:i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0    /* ymm0 += ymm1 */
    
    /* Move to next 4 elements */
    add     $32, %rsi              /* rsi += 32 (4 * 8 bytes) */
    add     $32, %rdx              /* rdx += 32 */
    
    dec     %rax                   /* decrement loop counter */
    jnz     .L_avx2_loop
    
    /* Reduce the 4 accumulated doubles to a single value */
    vhaddpd %ymm0, %ymm0, %ymm0    /* horizontal add */
    vhaddpd %ymm0, %ymm0, %ymm0    /* horizontal add again */
    
    /* Extract lower 64 bits (first double) to xmm0 */
    vextractf128 $0, %ymm0, %xmm0
    
    /* Handle remaining elements (n % 4) */
    mov     %rdi, %rax
    and     $3, %rax               /* rax = n % 4 */
    test    %rax, %rax
    jz      .L_done_avx2
    
    /* Continue with scalar loop for remaining elements */
    movapd  %xmm0, %xmm3           /* save accumulator */

.L_scalar_remainder:
    movsd   (%rsi), %xmm1          /* xmm1 = *x */
    mulsd   (%rdx), %xmm1          /* xmm1 *= *y */
    addsd   %xmm1, %xmm0           /* xmm0 += xmm1 */
    
    add     $8, %rsi
    add     $8, %rdx
    
    dec     %rax
    jnz     .L_scalar_remainder
    
    vzeroupper
    ret

.L_scalar_loop:
    /* Process all elements one at a time */
    xorpd   %xmm0, %xmm0           /* xmm0 = 0.0 */
    
.L_scalar_loop_iter:
    movsd   (%rsi), %xmm1          /* xmm1 = *x */
    mulsd   (%rdx), %xmm1          /* xmm1 *= *y */
    addsd   %xmm1, %xmm0           /* xmm0 += xmm1 */
    
    add     $8, %rsi
    add     $8, %rdx
    
    dec     %rdi
    jnz     .L_scalar_loop_iter
    
    ret

.L_done_avx2:
    vzeroupper
    ret

.L_zero:
    xorpd   %xmm0, %xmm0
    ret
