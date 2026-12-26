/* scal: Scale a vector by a scalar
 * void scal(long n, double a, double *x)
 * 
 * rdi = n (number of elements)
 * xmm0 = a (scalar multiplier)
 * rsi = x (pointer to array)
 */

.globl scal
scal:
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .scal_done
    
    /* Broadcast scalar 'a' to all lanes of a 256-bit register for AVX2 */
    /* xmm0 already contains the scalar as a double */
    
    /* We'll process 4 doubles at a time using AVX (256-bit) */
    /* First, broadcast xmm0 to ymm0 for AVX operations */
    vbroadcastsd %xmm0, %ymm0
    
    /* Initialize counter */
    xor %rax, %rax
    
    /* Calculate how many full 4-element chunks we can process */
    mov %rdi, %rcx
    shr $2, %rcx        /* rcx = n / 4 (number of 4-double chunks) */
    
    /* Process 4 doubles at a time */
.scal_loop_avx:
    cmp $0, %rcx
    jle .scal_remainder
    
    /* Load 4 doubles (32 bytes) from x[rax] */
    vmovupd (%rsi, %rax, 8), %ymm1
    
    /* Multiply by the scalar */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Store back */
    vmovupd %ymm1, (%rsi, %rax, 8)
    
    /* Increment counter and pointer */
    add $4, %rax
    dec %rcx
    jmp .scal_loop_avx
    
.scal_remainder:
    /* Handle remaining elements (0-3) */
    mov %rdi, %rcx
    and $3, %rcx        /* rcx = n % 4 */
    
.scal_loop_scalar:
    cmp $0, %rcx
    jle .scal_done
    
    /* Load single double */
    movsd (%rsi, %rax, 8), %xmm1
    
    /* Multiply by scalar */
    mulsd %xmm0, %xmm1
    
    /* Store back */
    movsd %xmm1, (%rsi, %rax, 8)
    
    /* Increment and continue */
    add $1, %rax
    dec %rcx
    jmp .scal_loop_scalar
    
.scal_done:
    /* Zero upper half of ymm0 to avoid issues with ymm register state */
    vzeroupper
    ret
