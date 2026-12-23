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
    
    /* Use AVX2 to process 4 doubles at a time when possible */
    cmp $4, %rdi
    jl .L_scalar_loop
    
    /* Broadcast scalar a to all 4 positions in ymm0 */
    vbroadcastsd %xmm0, %ymm0
    
    /* Calculate number of 4-element blocks */
    mov %rdi, %rax
    shr $2, %rax        /* rax = n / 4 */
    mov $0, %rcx        /* byte offset counter */
    
.L_avx_loop:
    cmp $0, %rax
    je .L_remainder
    
    /* Load 4 doubles from x[i*4] */
    vmovapd (%rsi, %rcx, 1), %ymm1
    
    /* Multiply by a */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Store result back */
    vmovapd %ymm1, (%rsi, %rcx, 1)
    
    /* Next block (32 bytes = 4 doubles) */
    add $32, %rcx
    dec %rax
    jmp .L_avx_loop
    
.L_remainder:
    /* Handle remaining elements (0-3) */
    mov %rdi, %rax
    and $3, %rax        /* rax = n % 4 */
    test %rax, %rax
    jz .L_end
    
    /* rcx already points to the first remaining element */
    /* Calculate byte offset for first remaining element */
    mov %rdi, %rdx
    and $~3, %rdx       /* rdx = (n / 4) * 4 */
    shl $3, %rdx        /* rdx = byte offset */
    
.L_scalar_loop:
    cmp %rdi, %rdx
    jge .L_end
    
    /* Load one double (rdx is in bytes, need to convert) */
    movsd (%rsi, %rdx, 1), %xmm1
    
    /* Multiply by a */
    mulsd %xmm0, %xmm1
    
    /* Store result back */
    movsd %xmm1, (%rsi, %rdx, 1)
    
    /* Next element (8 more bytes) */
    add $8, %rdx
    jmp .L_scalar_loop
    
.L_end:
    /* vzeroupper is needed after using ymm registers */
    vzeroupper
    ret
