.text
.globl scal

scal:
    /* Arguments:
       rdi = n (number of elements)
       xmm0 = a (scalar double)
       rsi = x (pointer to array of doubles)
    */
    
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .Lend
    
    /* Broadcast scalar a to all elements of ymm0 for AVX2 operations */
    vbroadcastsd %xmm0, %ymm0
    
    /* Process 4 doubles at a time with AVX2 */
    mov %rdi, %rax         /* rax = n */
    shr $2, %rax           /* rax = n / 4 (number of 4-element chunks) */
    
.Lloop_avx2:
    cmp $0, %rax
    je .Lremainder
    
    /* Load 4 doubles (32 bytes) and multiply by a */
    vmulpd (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    
    /* Move to next 4 elements */
    add $32, %rsi
    dec %rax
    jmp .Lloop_avx2
    
.Lremainder:
    /* Handle remaining elements (0-3) */
    and $3, %rdi           /* rdi = n % 4 */
    cmp $0, %rdi
    je .Lend
    
    /* Process remaining elements one at a time with SSE2 */
.Lloop_scalar:
    mulsd (%rsi), %xmm0
    movsd %xmm0, (%rsi)
    add $8, %rsi
    dec %rdi
    jnz .Lloop_scalar
    
.Lend:
    ret
