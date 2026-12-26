/* histogram.s - x86-64 histogram implementation using AVX for zeroing */
#include <linux/unistd.h>

.section .text
.globl histogram
.type histogram, @function

histogram:
    /* Arguments per System V AMD64 ABI:
     *   rdi = n (number of elements)
     *   rsi = data (const long*)
     *   rdx = nbins (number of bins)
     *   rcx = hist (long*)
     */
    mov     r8, rcx          /* r8 = hist (output array) */
    mov     r9, rdi          /* r9 = n */
    mov     r10, rsi         /* r10 = data */
    mov     r11, rdx         /* r11 = nbins */

    /* Zero-initialize hist array using AVX (256-bit stores = 4 x 64-bit) */
    vxorpd  ymm0, ymm0, ymm0         /* ymm0 = 0 */
    mov     rdi, r8                  /* rdi = current hist pointer for zeroing */
    mov     rcx, r11                 /* rcx = nbins */
    shr     rcx, 2                   /* rcx = number of 4-element chunks */
    jz      .zero_scalar

.zero_vector:
    vmovupd [rdi], ymm0              /* store 4 zeros */
    add     rdi, 32                  /* advance by 32 bytes (4*8) */
    dec     rcx
    jnz     .zero_vector

.zero_scalar:
    and     r11, 3                   /* r11 = remaining elements (0-3) */
    jz      .main_loop

.zero_scalar_loop:
    mov     QWORD PTR [rdi], 0
    add     rdi, 8
    dec     r11
    jnz     .zero_scalar_loop

    /* Main histogram loop: process 4 elements per iteration */
.main_loop:
    mov     rcx, r9                  /* rcx = n */
    shr     rcx, 2                   /* rcx = number of 4-element chunks */
    jz      .scalar_loop

.vector_loop:
    /* Load 4 data elements (scalar loads, but could be vectorized if desired) */
    mov     rax, [r10]               /* data[0] */
    mov     rdx, [r10 + 8]           /* data[1] */
    mov     rsi, [r10 + 16]          /* data[2] */
    mov     rdi, [r10 + 24]          /* data[3] */

    /* Increment corresponding histogram bins */
    inc     QWORD PTR [r8 + rax*8]
    inc     QWORD PTR [r8 + rdx*8]
    inc     QWORD PTR [r8 + rsi*8]
    inc     QWORD PTR [r8 + rdi*8]

    add     r10, 32                  /* advance data pointer by 4 elements */
    dec     rcx
    jnz     .vector_loop

    /* Handle remaining 0-3 elements */
.scalar_loop:
    and     r9, 3                    /* r9 = remaining elements */
    jz      .done

.scalar_loop_body:
    mov     rax, [r10]
    inc     QWORD PTR [r8 + rax*8]
    add     r10, 8
    dec     r9
    jnz     .scalar_loop_body

.done:
    ret

.size histogram, .-histogram
