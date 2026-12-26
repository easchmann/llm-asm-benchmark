/* histogram.S - x86-64 histogram implementation using AVX for zeroing */
#include <linux/unistd.h>

.text
.globl histogram
.type histogram, @function

histogram:
    /* Register assignment per System V AMD64 ABI:
     * rdi = n (number of data elements)
     * rsi = data (pointer to input array)
     * rdx = nbins (number of histogram bins)
     * rcx = hist (pointer to output histogram array)
     *
     * Working registers:
     * r8  = copy of n (loop counter for counting)
     * r9  = copy of data (current data pointer)
     * r10 = copy of nbins (used for zeroing loop, later for unrolled count)
     * r11 = temporary for zeroing pointer (starts as hist)
     * rax = temporary for loaded data values and address calculations
     * ymm0 = zero vector (256-bit) for fast histogram clearing
     * xmm0 = lower half of ymm0 (zero) for 128-bit remainder stores
     */

    /* ---- Zero histogram (hist[0..nbins-1] = 0) ---- */
    mov     r10, rdx            # r10 = nbins
    mov     r11, rcx            # r11 = hist (zeroing pointer)

    mov     rax, r10
    shr     rax, 2              # rax = nbins / 4 (number of 256-bit chunks)
    and     r10, 3              # r10 = nbins % 4 (remainder elements)

    vxorps  ymm0, ymm0, ymm0    # ymm0 = 4 x 64-bit zeros

    test    rax, rax
    jz      .Lzero_remainder

.Lzero_chunk_loop:
    vmovdqu [r11], ymm0         # store 4 zeros (unaligned)
    add     r11, 32             # advance by 4 * 8 bytes
    dec     rax
    jnz     .Lzero_chunk_loop

.Lzero_remainder:
    test    r10, r10
    jz      .Lzero_done

    cmp     r10, 2
    jl      .Lzero_one
    # r10 >= 2: store 2 zeros via 128-bit store
    vmovdqu [r11], xmm0         # store 2 zeros (unaligned)
    add     r11, 16
    sub     r10, 2

.Lzero_one:
    test    r10, r10
    jz      .Lzero_done
    # r10 == 1: store single zero
    mov     QWORD PTR [r11], 0

.Lzero_done:
    /* ---- Counting loop (hist[data[i]]++) ---- */
    mov     r8, rdi             # r8 = n
    mov     r9, rsi             # r9 = data pointer
    # rcx still holds hist base (unchanged during zeroing)

    mov     r10, r8
    shr     r10, 2              # r10 = n / 4 (unrolled iterations)
    and     r8, 3               # r8 = n % 4 (remainder elements)

    test    r10, r10
    jz      .Lcount_remainder

.Lcount_unrolled:
    /* Process 4 elements per iteration */
    mov     rax, [r9]           # data[i]
    incq    (%rcx,%rax,8)       # hist[rax]++

    mov     rax, [r9+8]         # data[i+1]
    incq    (%rcx,%rax,8)       # hist[rax]++

    mov     rax, [r9+16]        # data[i+2]
    incq    (%rcx,%rax,8)       # hist[rax]++

    mov     rax, [r9+24]        # data[i+3]
    incq    (%rcx,%rax,8)       # hist[rax]++

    add     r9, 32              # advance data pointer by 4 elements
    dec     r10
    jnz     .Lcount_unrolled

.Lcount_remainder:
    test    r8, r8
    jz      .Lreturn

.Lcount_scalar:
    mov     rax, [r9]
    incq    (%rcx,%rax,8)
    add     r9, 8
    dec     r8
    jnz     .Lcount_scalar

.Lreturn:
    ret

.size histogram, .-histogram
