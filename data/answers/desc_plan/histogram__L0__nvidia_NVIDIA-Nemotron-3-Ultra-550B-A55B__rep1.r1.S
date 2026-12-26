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
    movq    %rdx, %r10            # r10 = nbins
    movq    %rcx, %r11            # r11 = hist (zeroing pointer)

    movq    %r10, %rax
    shrq    $2, %rax              # rax = nbins / 4 (number of 256-bit chunks)
    andq    $3, %r10              # r10 = nbins % 4 (remainder elements)

    vxorps  %ymm0, %ymm0, %ymm0   # ymm0 = 4 x 64-bit zeros

    testq   %rax, %rax
    jz      .Lzero_remainder

.Lzero_chunk_loop:
    vmovdqu %ymm0, (%r11)         # store 4 zeros (unaligned)
    addq    $32, %r11             # advance by 4 * 8 bytes
    decq    %rax
    jnz     .Lzero_chunk_loop

.Lzero_remainder:
    testq   %r10, %r10
    jz      .Lzero_done

    cmpq    $2, %r10
    jl      .Lzero_one
    # r10 >= 2: store 2 zeros via 128-bit store
    vmovdqu %xmm0, (%r11)         # store 2 zeros (unaligned)
    addq    $16, %r11
    subq    $2, %r10

.Lzero_one:
    testq   %r10, %r10
    jz      .Lzero_done
    # r10 == 1: store single zero
    movq    $0, (%r11)

.Lzero_done:
    /* ---- Counting loop (hist[data[i]]++) ---- */
    movq    %rdi, %r8             # r8 = n
    movq    %rsi, %r9             # r9 = data pointer
    # rcx still holds hist base (unchanged during zeroing)

    movq    %r8, %r10
    shrq    $2, %r10              # r10 = n / 4 (unrolled iterations)
    andq    $3, %r8               # r8 = n % 4 (remainder elements)

    testq   %r10, %r10
    jz      .Lcount_remainder

.Lcount_unrolled:
    /* Process 4 elements per iteration */
    movq    (%r9), %rax           # data[i]
    incq    (%rcx,%rax,8)         # hist[rax]++

    movq    8(%r9), %rax          # data[i+1]
    incq    (%rcx,%rax,8)         # hist[rax]++

    movq    16(%r9), %rax         # data[i+2]
    incq    (%rcx,%rax,8)         # hist[rax]++

    movq    24(%r9), %rax         # data[i+3]
    incq    (%rcx,%rax,8)         # hist[rax]++

    addq    $32, %r9              # advance data pointer by 4 elements
    decq    %r10
    jnz     .Lcount_unrolled

.Lcount_remainder:
    testq   %r8, %r8
    jz      .Lreturn

.Lcount_scalar:
    movq    (%r9), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %r9
    decq    %r8
    jnz     .Lcount_scalar

.Lreturn:
    ret

.size histogram, .-histogram
