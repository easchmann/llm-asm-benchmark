.globl axpy

/*
 * void axpy(long n, double a, const double *x, double *y)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of elements)
 *   xmm0 = a (scalar double)
 *   rsi = x (pointer to input array)
 *   rdx = y (pointer to output/input array)
 */

.section .text
axpy:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .done
    
    /* Check if we can use AVX2 (process 4 doubles at a time) */
    cmp $4, %rdi
    jl .scalar_loop
    
    /* Broadcast 'a' to all elements of ymm0 */
    vbroadcastsd %xmm0, %ymm0
    
    mov %rdi, %rcx          /* rcx = n */
    xor %rax, %rax          /* rax = i = 0 */
    
.avx2_loop:
    /* Check if we have at least 4 more elements */
    mov %rcx, %r8
    sub %rax, %r8           /* r8 = remaining elements */
    cmp $4, %r8
    jl .scalar_loop_setup
    
    /* Load 4 doubles from x[i] into ymm1 */
    vmovupd (%rsi, %rax, 8), %ymm1
    
    /* Load 4 doubles from y[i] into ymm2 */
    vmovupd (%rdx, %rax, 8), %ymm2
    
    /* Multiply: ymm1 = a * x[i] */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Add: ymm1 = a * x[i] + y[i] */
    vaddpd %ymm2, %ymm1, %ymm1
    
    /* Store result back to y[i] */
    vmovupd %ymm1, (%rdx, %rax, 8)
    
    /* Move to next 4 elements */
    add $4, %rax
    cmp %rcx, %rax
    jl .avx2_loop
    
    jmp .done

.scalar_loop_setup:
    /* Convert back to scalar loop if needed */
    cmp %rcx, %rax
    jge .done

.scalar_loop:
    /* Process remaining elements one at a time */
    movsd (%rsi, %rax, 8), %xmm1    /* xmm1 = x[i] */
    movsd (%rdx, %rax, 8), %xmm2    /* xmm2 = y[i] */
    
    mulsd %xmm0, %xmm1              /* xmm1 = a * x[i] */
    addsd %xmm2, %xmm1              /* xmm1 = a * x[i] + y[i] */
    
    movsd %xmm1, (%rdx, %rax, 8)    /* y[i] = result */
    
    inc %rax
    cmp %rdi, %rax
    jl .scalar_loop

.done:
    ret
