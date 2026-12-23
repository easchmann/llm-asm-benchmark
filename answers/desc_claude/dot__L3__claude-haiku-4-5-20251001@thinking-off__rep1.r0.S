.globl dot
.type dot, @function
dot:
    /* Arguments:
       rdi = n (number of elements)
       rsi = x (pointer to double array)
       rdx = y (pointer to double array)
       
       Return value in xmm0 (first 8 bytes of double result)
    */
    
    /* Handle edge cases and initialize */
    cmp $0, %rdi
    jle .Lempty
    
    /* Initialize accumulator to 0.0 */
    xorpd %xmm0, %xmm0
    
    /* Check if we have at least 4 elements for AVX2 processing */
    cmp $4, %rdi
    jl .Lscalar_loop
    
    /* AVX2 path: process 4 doubles at a time */
    xor %rax, %rax              /* Counter for processed elements */
    vxorpd %ymm0, %ymm0, %ymm0  /* Accumulator in YMM0 */
    
.Lavx2_loop:
    /* Check if we can process 4 more elements */
    lea (%rax, %rax, 1), %rcx
    lea (%rcx, %rcx, 2), %rcx   /* rcx = rax * 3 (for byte offset calc) */
    shl $3, %rcx                 /* rcx = rax * 24, but we want rax * 8 * 4 */
    
    mov %rax, %rcx
    add $4, %rcx
    cmp %rcx, %rdi
    jl .Lavx2_done
    
    /* Load 4 doubles from x and y */
    mov %rax, %rcx
    shl $3, %rcx                 /* rcx = rax * 8 (byte offset) */
    
    vmovupd (%rsi, %rcx), %ymm1  /* Load 4 doubles from x */
    vmovupd (%rdx, %rcx), %ymm2  /* Load 4 doubles from y */
    
    /* Multiply and accumulate */
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rax
    jmp .Lavx2_loop
    
.Lavx2_done:
    /* Horizontal sum of YMM0 */
    /* ymm0 contains [d0, d1, d2, d3] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    /* xmm0 contains [d0+d2, d1+d3] */
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    /* Now process remaining elements (if any) */
    cmp %rax, %rdi
    je .Ldone
    
.Lscalar_loop:
    /* Process remaining elements one by one */
    cmp %rax, %rdi
    jle .Ldone
    
    mov %rax, %rcx
    shl $3, %rcx                 /* rcx = rax * 8 */
    
    movsd (%rsi, %rcx), %xmm1    /* Load double from x */
    movsd (%rdx, %rcx), %xmm2    /* Load double from y */
    
    mulsd %xmm2, %xmm1           /* Multiply */
    addsd %xmm1, %xmm0           /* Add to accumulator */
    
    inc %rax
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper                   /* Clear upper 128 bits of YMM registers */
    ret
    
.Lempty:
    /* Return 0.0 if n <= 0 */
    xorpd %xmm0, %xmm0
    ret
