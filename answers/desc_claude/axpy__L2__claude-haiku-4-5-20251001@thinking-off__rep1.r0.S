/* x86-64 assembly implementation of axpy: y = a*x + y */
.globl axpy
.text
axpy:
    /* Arguments (System V AMD64 ABI):
       rdi = n (number of elements)
       xmm0 = a (scalar, double)
       rsi = x (pointer to input vector)
       rdx = y (pointer to output vector)
    */
    
    /* Handle n <= 0 */
    cmp $0, %rdi
    jle .L_end
    
    /* Broadcast scalar 'a' to all 4 doubles in ymm0 for AVX2 */
    vbroadcastsd %xmm0, %ymm0
    
    /* Process 4 elements at a time with AVX2 */
    mov %rdi, %rcx
    shr $2, %rcx            /* rcx = n / 4 */
    jz .L_scalar_loop       /* if n < 4, skip to scalar loop */
    
.L_avx2_loop:
    /* Load 4 elements from x */
    vmovupd (%rsi), %ymm1
    
    /* Load 4 elements from y */
    vmovupd (%rdx), %ymm2
    
    /* Multiply x by a: ymm1 = a * x */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Add y: ymm1 = a*x + y */
    vaddpd %ymm2, %ymm1, %ymm1
    
    /* Store result back to y */
    vmovupd %ymm1, (%rdx)
    
    /* Move to next 4 elements */
    add $32, %rsi           /* x += 4 doubles (32 bytes) */
    add $32, %rdx           /* y += 4 doubles (32 bytes) */
    
    dec %rcx
    jnz .L_avx2_loop
    
.L_scalar_loop:
    /* Handle remaining elements (0-3) */
    mov %rdi, %rcx
    and $3, %rcx            /* rcx = n % 4 */
    jz .L_end
    
.L_scalar_loop_iter:
    /* Load one double from x */
    movsd (%rsi), %xmm1
    
    /* Load one double from y */
    movsd (%rdx), %xmm2
    
    /* Multiply x by a */
    mulsd %xmm0, %xmm1
    
    /* Add y */
    addsd %xmm2, %xmm1
    
    /* Store result back to y */
    movsd %xmm1, (%rdx)
    
    /* Move to next element */
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .L_scalar_loop_iter
    
.L_end:
    vzeroupper              /* Clear upper 128 bits of YMM registers */
    ret
