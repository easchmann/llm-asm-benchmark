/* popcount(long n, const unsigned long *a, long *counts)
 * rdi = n, rsi = a, rdx = counts
 */
.globl popcount
.text
popcount:
    /* Validate n > 0 (spec guarantees n >= 1) */
    test    %rdi, %rdi
    jle     .done
    
    xor     %rcx, %rcx          /* rcx = loop counter (i) */
    
.loop:
    cmp     %rcx, %rdi          /* if i >= n, exit loop */
    jge     .done
    
    /* Load a[i] into rax */
    mov     (%rsi, %rcx, 8), %rax
    
    /* Compute popcount using bit manipulation */
    xor     %r8, %r8            /* r8 will hold the count */
    
    /* Use a standard popcount algorithm */
    mov     %rax, %r9           /* r9 = working value */
    
.count_bits:
    test    %r9, %r9
    jz      .count_done
    
    lea     -1(%r9), %r10
    and     %r10, %r9           /* Clear the lowest set bit */
    add     $1, %r8             /* Increment counter */
    jmp     .count_bits
    
.count_done:
    /* Store count in counts[i] */
    mov     %r8, (%rdx, %rcx, 8)
    
    add     $1, %rcx            /* i++ */
    jmp     .loop
    
.done:
    ret
