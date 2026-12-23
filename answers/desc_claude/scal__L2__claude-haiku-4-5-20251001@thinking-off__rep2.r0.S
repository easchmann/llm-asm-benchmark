/* scal - Scale a vector by a scalar
 * void scal(long n, double a, double *x)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = n (number of elements)
 * xmm0 = a (scalar, double precision)
 * rsi = x (pointer to array of doubles)
 */

.global scal
.type scal, @function

scal:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .done
    
    /* Broadcast scalar a into xmm0 (already contains the scalar in lower 64 bits) */
    movsd %xmm0, %xmm0      /* Ensure xmm0 has a in both 64-bit lanes after AVX ops */
    
    /* Check if we can use AVX2 for faster processing */
    cmp $4, %rdi
    jl .loop_sse2_start
    
    /* Prepare for AVX2 loop (4 doubles per iteration using ymm) */
    vbroadcastsd %xmm0, %ymm0  /* Broadcast scalar a to all 4 doubles in ymm0 */
    mov $0, %rax                 /* Index counter */
    mov %rdi, %rcx               /* Copy n to rcx */
    shr $2, %rcx                 /* rcx = n / 4 (number of 4-double iterations) */
    
.loop_avx2:
    cmp $0, %rcx
    jle .remaining_sse2
    
    /* Load 4 doubles from x[i:i+4] into ymm1 */
    vmovupd (%rsi, %rax, 8), %ymm1
    
    /* Multiply by scalar: ymm1 = ymm1 * ymm0 */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Store back to x[i:i+4] */
    vmovupd %ymm1, (%rsi, %rax, 8)
    
    /* Move to next 4 elements */
    add $4, %rax
    dec %rcx
    jmp .loop_avx2
    
.remaining_sse2:
    /* Handle remaining elements (0-3) with SSE2 */
    mov %rdi, %rcx
    and $3, %rcx                /* rcx = n % 4 */
    
.loop_sse2_start:
    mov %rdi, %rcx
    
.loop_sse2:
    cmp $0, %rcx
    jle .done
    
    /* Load one double from x[i] into xmm1 */
    movsd (%rsi), %xmm1
    
    /* Multiply by scalar: xmm1 = xmm1 * xmm0 */
    mulsd %xmm0, %xmm1
    
    /* Store back to x[i] */
    movsd %xmm1, (%rsi)
    
    /* Move to next element */
    add $8, %rsi
    dec %rcx
    jmp .loop_sse2
    
.done:
    ret

.size scal, .-scal
