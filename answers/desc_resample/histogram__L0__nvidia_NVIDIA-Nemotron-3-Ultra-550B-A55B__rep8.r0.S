# histogram.S - x86-64 implementation of histogram function
# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI: n=rdi, data=rsi, nbins=rdx, hist=rcx

.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero-initialize hist array using AVX2 256-bit stores (4 longs per store)
    vxorps  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rcx, %r8                    # r8 = hist pointer (working copy)
    mov     %rdx, %r9                    # r9 = nbins
    shr     $2, %r9                      # r9 = nbins / 4 (number of ymm stores)
    test    %r9, %r9
    jz      .zero_remainder
    .p2align 4
.zero_loop:
    vmovdqu %ymm0, (%r8)                 # store 4 zeros (unaligned)
    add     $32, %r8                     # advance by 32 bytes (4 longs)
    dec     %r9
    jnz     .zero_loop

.zero_remainder:
    mov     %rdx, %r9                    # r9 = nbins
    and     $3, %r9                      # r9 = nbins % 4
    test    %r9, %r9
    jz      .zero_done
    xor     %rax, %rax                   # rax = 0
    .p2align 4
.rem_loop:
    mov     %rax, (%r8)                  # scalar store for remainder
    add     $8, %r8
    dec     %r9
    jnz     .rem_loop

.zero_done:
    # Main histogram loop: for each data[i], increment hist[data[i]]
    test    %rdi, %rdi                   # n == 0?
    jz      .done
    # rdi = n (counter), rsi = data pointer, rcx = hist base (unchanged)
    .p2align 4
.inc_loop:
    mov     (%rsi), %rax                 # load data[i] (index)
    addq    $1, (%rcx, %rax, 8)          # hist[index]++
    add     $8, %rsi                     # next data element
    dec     %rdi
    jnz     .inc_loop

.done:
    ret
.size histogram, .-histogram
