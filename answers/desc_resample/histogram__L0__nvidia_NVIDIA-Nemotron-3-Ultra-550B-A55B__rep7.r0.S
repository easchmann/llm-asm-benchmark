/*
 * histogram.S - Vectorized histogram computation
 * 
 * void histogram(long n, const long *data, long nbins, long *hist)
 * 
 * Arguments per System V AMD64 ABI:
 *   rdi = n        (number of data elements)
 *   rsi = data     (pointer to input data array)
 *   rdx = nbins    (number of histogram bins)
 *   rcx = hist     (pointer to output histogram array)
 * 
 * Uses AVX2 for zeroing the histogram array, then scalar loop for incrementing.
 */

#include <asm/unistd.h>

.text
.balign 32
.globl histogram
.type histogram, @function

histogram:
    /* Save callee-saved registers if we use them. We'll only use caller-saved. */
    
    /* Zero the histogram array using AVX2 256-bit stores (4 longs per store). */
    vxorps  %ymm0, %ymm0, %ymm0          # Zero YMM0
    mov     %rcx, %r9                    # r9 = hist pointer for zeroing
    mov     %rdx, %r8                    # r8 = nbins
    shr     $2, %r8                      # r8 = nbins / 4 (number of 256-bit stores)
    test    %r8, %r8
    jz      .Lzero_remainder
.Lzero_vec_loop:
    vmovdqu %ymm0, (%r9)                 # Store 4 zeros
    add     $32, %r9                     # Advance pointer by 32 bytes
    dec     %r8
    jnz     .Lzero_vec_loop
.Lzero_remainder:
    and     $3, %rdx                     # rdx = nbins % 4
    jz      .Lzero_done
.Lzero_scalar_loop:
    movq    $0, (%r9)                    # Store single zero
    add     $8, %r9
    dec     %rdx
    jnz     .Lzero_scalar_loop
.Lzero_done:
    
    /* Increment histogram bins for each data element.
     * Loop unrolled by 4 to reduce overhead. */
    mov     %rdi, %r8                    # r8 = n
    shr     $2, %r8                      # r8 = n / 4
    test    %r8, %r8
    jz      .Linc_remainder
.Linc_loop4:
    /* Load 4 data values */
    mov     (%rsi), %r9                  # data[i]
    mov     8(%rsi), %r10                # data[i+1]
    mov     16(%rsi), %r11               # data[i+2]
    mov     24(%rsi), %rax               # data[i+3]
    /* Increment corresponding histogram bins */
    incq    (%rcx, %r9, 8)
    incq    (%rcx, %r10, 8)
    incq    (%rcx, %r11, 8)
    incq    (%rcx, %rax, 8)
    add     $32, %rsi                    # Advance data pointer by 4 elements
    dec     %r8
    jnz     .Linc_loop4
.Linc_remainder:
    and     $3, %rdi                     # rdi = n % 4
    jz      .Ldone
.Linc_loop1:
    mov     (%rsi), %r9
    incq    (%rcx, %r9, 8)
    add     $8, %rsi
    dec     %rdi
    jnz     .Linc_loop1
.Ldone:
    vzeroupper                           # Clean up AVX state
    ret

.size histogram, .-histogram
