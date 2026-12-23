/* x86-64 assembly implementation of scal function
 * void scal(long n, double a, double *x)
 * 
 * Arguments (System V x86-64 calling convention):
 * rdi = n (number of elements)
 * xmm0 = a (scalar double to multiply)
 * rsi = x (pointer to array of doubles)
 */

.global scal
.text
scal:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .done
    
    /* Replicate scalar 'a' to ymm0 for 4 doubles at a time */
    vunpcklpd %xmm0, %xmm0, %xmm0  /* xmm0 = [a, a] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* ymm0 = [a, a, a, a] */
    
    /* Process elements */
    mov $0, %rcx                    /* loop counter */
    
.loop:
    /* Check if we have at least 4 elements remaining */
    mov %rdi, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl .scalar_tail
    
    /* Load 4 doubles, multiply, store */
    vmulpd (%rsi, %rcx, 8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)
    
    add $4, %rcx
    jmp .loop

.scalar_tail:
    /* Process remaining 0-3 elements */
    cmp %rdi, %rcx
    jge .done
    
    vextractf128 $0, %ymm0, %xmm0
    
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rcx, 8)
    
    inc %rcx
    jmp .scalar_tail

.done:
    ret
