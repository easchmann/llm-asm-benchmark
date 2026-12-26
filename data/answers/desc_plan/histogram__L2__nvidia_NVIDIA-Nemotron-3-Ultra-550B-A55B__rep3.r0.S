#include <linux/unistd.h>

.text
.globl histogram
.type histogram, @function

histogram:
    /* 
     * System V AMD64 calling convention:
     * RDI = n (number of elements)
     * RSI = data (pointer to input array)
     * RDX = nbins (number of histogram bins)
     * RCX = hist (pointer to output histogram array)
     */

    /* Preserve arguments in caller-saved registers for the loops */
    mov     %rdi, %r8          /* R8 = n (main loop counter) */
    mov     %rdx, %r9          /* R9 = nbins (zeroing loop counter) */
    mov     %rcx, %r10         /* R10 = hist (base address of histogram) */
    /* RSI already holds data pointer */

    /* --- Zeroing the histogram array --- */
    xor     %rax, %rax         /* RAX = 0 (value to store) */
    mov     %r9, %rcx          /* RCX = nbins (counter for rep stosq) */
    mov     %r10, %rdi         /* RDI = hist (destination pointer) */
    rep     stosq              /* Store 8-byte zeros to [RDI], RCX times */

    /* --- Main histogram accumulation loop --- */
    test    %r8, %r8           /* Check if n == 0 (though spec says n >= 1) */
    jz      .Lend              /* If zero, skip loop */

.Lloop:
    mov     (%rsi), %rax       /* Load data[i] (8 bytes) into RAX */
    incq    (%r10, %rax, 8)    /* Increment hist[data[i]] (8 bytes per bin) */
    add     $8, %rsi           /* Advance data pointer by 8 bytes (sizeof(long)) */
    dec     %r8                /* Decrement element counter */
    jnz     .Lloop             /* Loop until R8 == 0 */

.Lend:
    ret

.size histogram, .-histogram
