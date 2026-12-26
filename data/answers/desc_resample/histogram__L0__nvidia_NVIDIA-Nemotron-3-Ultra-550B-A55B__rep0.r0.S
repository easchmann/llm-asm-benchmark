/* histogram.S - x86-64 implementation of histogram function */
/* System V AMD64 ABI, AT&T syntax */

#include <sys/asm.h>

.section .text
.global histogram
.type histogram, @function
.align 16

histogram:
    /* Arguments:
       rdi = n
       rsi = data
       rdx = nbins
       rcx = hist
    */

    /* Save arguments to caller-saved registers for convenience */
    mov     r10, rdi        /* n */
    mov     r11, rsi        /* data */
    mov     r9,  rdx        /* nbins */
    mov     r8,  rcx        /* hist (base pointer) */

    /* ===== Zero-initialize hist[0..nbins-1] ===== */
    /* Use AVX2 256-bit stores (4 longs per store) */
    vpxor   ymm0, ymm0, ymm0        /* ymm0 = 0 */
    mov     rdi, r8                 /* rdi = hist pointer for zeroing */
    mov     rax, r9
    shr     rax, 2                  /* rax = nbins / 4 */
    test    rax, rax
    jz      .Lzero_remainder

.Lzero_vector:
    vmovdqu [rdi], ymm0             /* store 4 zeros */
    add     rdi, 32                 /* advance by 4*8 = 32 bytes */
    dec     rax
    jnz     .Lzero_vector

.Lzero_remainder:
    mov     rax, r9
    and     rax, 3                  /* rax = nbins % 4 */
    test    rax, rax
    jz      .Lhist_zeroed

.Lzero_scalar:
    mov     QWORD PTR [rdi], 0
    add     rdi, 8
    dec     rax
    jnz     .Lzero_scalar

.Lhist_zeroed:
    /* Transition from AVX to scalar code */
    vzeroupper

    /* ===== Increment bins: for each data[i], hist[data[i]]++ ===== */
    /* r10 = n, r11 = data, r8 = hist */
    mov     rax, r10
    shr     rax, 2                  /* process 4 elements per iteration */
    test    rax, rax
    jz      .Linc_remainder

.Linc_loop4:
    /* Load 4 indices from data */
    mov     rdi, [r11]              /* data[0] */
    mov     rsi, [r11 + 8]          /* data[1] */
    mov     rdx, [r11 + 16]         /* data[2] */
    mov     rcx, [r11 + 24]         /* data[3] */
    add     r11, 32                 /* advance data pointer */

    /* Increment corresponding histogram bins */
    inc     QWORD PTR [r8 + rdi*8]
    inc     QWORD PTR [r8 + rsi*8]
    inc     QWORD PTR [r8 + rdx*8]
    inc     QWORD PTR [r8 + rcx*8]

    dec     rax
    jnz     .Linc_loop4

.Linc_remainder:
    mov     rax, r10
    and     rax, 3                  /* remaining elements (0..3) */
    test    rax, rax
    jz      .Ldone

.Linc_loop1:
    mov     rdi, [r11]
    add     r11, 8
    inc     QWORD PTR [r8 + rdi*8]
    dec     rax
    jnz     .Linc_loop1

.Ldone:
    ret

.size histogram, .-histogram
