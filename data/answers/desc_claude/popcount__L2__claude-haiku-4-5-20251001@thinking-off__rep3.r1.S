/* popcount(long n, const unsigned long *a, long *counts)
 * rdi = n, rsi = a, rdx = counts
 */
.globl popcount
.text
popcount:
    /* rdi = n, rsi = a, rdx = counts */
    xor     %rcx, %rcx          /* rcx = loop counter (i) */
    
.loop:
    cmp     %rcx, %rdi          /* if i >= n, exit loop */
    jge     .done
    
    /* Load a[i] into rax */
    mov     (%rsi, %rcx, 8), %rax
    
    /* Compute popcount of rax using Brian Kernighan's algorithm */
    xor     %r8d, %r8d          /* r8 will hold the bit count (zero entire 64-bit register) */
    
    mov     %rax, %r9           /* r9 = working copy of value */
    
.count_bits:
    test    %r9, %r9            /* if r9 == 0, we're done counting */
    jz      .count_done
    
    /* r9 & (r9 - 1) clears the lowest set bit */
    lea     -1(%r9), %r10
    and     %r10, %r9
    
    add     $1, %r8             /* increment counter */
    jmp     .count_bits
    
.count_done:
    /* Store count in counts[i] */
    mov     %r8, (%rdx, %rcx, 8)
    
    add     $1, %rcx            /* i++ */
    jmp     .loop
    
.done:
    ret
