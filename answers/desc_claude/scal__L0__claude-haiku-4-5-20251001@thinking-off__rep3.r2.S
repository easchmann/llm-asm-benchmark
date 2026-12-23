.globl scal
.type scal, @function
scal:
    /* Arguments (System V AMD64 ABI):
       rdi = n (number of elements)
       xmm0 = a (scalar double)
       rsi = x (pointer to array of doubles)
    */
    
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .L_end
    
    /* Use AVX2 to process 4 doubles at a time when n >= 4 */
    cmp $4, %rdi
    jl .L_scalar_loop_init
    
    /* Broadcast scalar a to all 4 positions in ymm0 */
    vbroadcastsd %xmm0, %ymm0
    
    /* Calculate number of 4-element blocks */
    mov %rdi, %rax
    shr $2, %rax        /* rax = n / 4 */
    xor %rcx, %rcx      /* element index counter */
    
.L_avx_loop:
    cmp $0, %rax
    je .L_remainder
    
    /* Load 4 doubles from x[rcx] */
    vmovapd (%rsi, %rcx, 8), %ymm1
    
    /* Multiply by a */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Store result back */
    vmovapd %ymm1, (%rsi, %rcx, 8)
    
    /* Next block (4 elements) */
    add $4, %rcx
    dec %rax
    jmp .L_avx_loop
    
.L_remainder:
    /* Handle remaining elements (0-3) */
    mov %rdi, %rax
    and $3, %rax        /* rax = n % 4 */
    test %rax, %rax
    jz .L_end
    
    /* rcx already points to the first remaining element index */
    
.L_scalar_loop:
    cmp %rcx, %rdi
    jle .L_end
    
    /* Load one double from x[rcx] */
    movsd (%rsi, %rcx, 8), %xmm1
    
    /* Multiply by a */
    mulsd %xmm0, %xmm1
    
    /* Store result back */
    movsd %xmm1, (%rsi, %rcx, 8)
    
    /* Next element */
    inc %rcx
    jmp .L_scalar_loop

.L_scalar_loop_init:
    /* For small n, just use scalar loop */
    xor %rcx, %rcx
    jmp .L_scalar_loop
    
.L_end:
    /* vzeroupper is needed after using ymm registers */
    vzeroupper
    ret
