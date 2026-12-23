.globl dot
.section .text
.align 16

/* 
 * double dot(long n, const double *x, const double *y)
 * rdi = n, rsi = x, rdx = y
 * Return result in xmm0
 */
dot:
    /* Initialize accumulator to zero */
    xorpd %xmm0, %xmm0
    
    /* Handle n <= 0 case (though n >= 1 per spec) */
    cmp $0, %rdi
    jle .L_return
    
    /* Check if we can process 4 elements at once */
    cmp $4, %rdi
    jl .L_scalar_loop
    
    /* Initialize 2 accumulators (ymm0 and ymm1 for 4 doubles each) */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    
    /* Process 8 elements per iteration (2 ymm registers worth) */
    mov %rdi, %rax
    shr $3, %rax            /* rax = n / 8 */
    test %rax, %rax
    jz .L_residual_4
    
.L_loop_8:
    /* Load 4 doubles from x and y */
    vmovupd 0(%rsi), %ymm2
    vmovupd 0(%rdx), %ymm3
    
    /* Load next 4 doubles from x and y */
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    
    /* Multiply and accumulate */
    vmulpd %ymm2, %ymm3, %ymm2
    vmulpd %ymm4, %ymm5, %ymm4
    
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm4, %ymm1, %ymm1
    
    /* Advance pointers */
    add $64, %rsi
    add $64, %rdx
    
    dec %rax
    jnz .L_loop_8
    
.L_residual_4:
    /* Add the two accumulators together */
    vaddpd %ymm1, %ymm0, %ymm0
    
    /* Check for remaining 4 elements */
    mov %rdi, %rax
    and $7, %rax            /* rax = n % 8 */
    cmp $4, %rax
    jl .L_residual_2
    
    /* Process 4 remaining elements */
    vmovupd 0(%rsi), %ymm2
    vmovupd 0(%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    add $32, %rsi
    add $32, %rdx
    sub $4, %rax
    
.L_residual_2:
    /* Convert ymm0 to xmm0 (extract lower 128 bits) */
    vextractf128 $0, %ymm0, %xmm0
    
    /* Add upper 128 bits to xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    
    /* Check for remaining 2 elements */
    cmp $2, %rax
    jl .L_residual_1
    
    /* Process 2 remaining elements */
    movupd 0(%rsi), %xmm1
    movupd 0(%rdx), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    
    add $16, %rsi
    add $16, %rdx
    sub $2, %rax
    
.L_residual_1:
    /* Check for last element */
    cmp $1, %rax
    jne .L_return
    
    /* Process last element */
    movsd 0(%rsi), %xmm1
    movsd 0(%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    jmp .L_return
    
.L_scalar_loop:
    /* For very small n, use scalar loop */
    xorpd %xmm0, %xmm0
    test %rdi, %rdi
    jz .L_return
    
.L_scalar:
    movsd 0(%rsi), %xmm1
    movsd 0(%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar
    
.L_return:
    vzeroupper
    ret
