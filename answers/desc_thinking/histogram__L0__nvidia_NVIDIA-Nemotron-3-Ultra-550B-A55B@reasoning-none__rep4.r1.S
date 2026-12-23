.section .text
.balign 16
.globl histogram
.type histogram, @function
histogram:
    /* System V AMD64 ABI register mapping:
     * rdi = n (number of elements)
     * rsi = data (const long *input)
     * rdx = nbins (number of bins)
     * rcx = hist (long *output)
     */

    /* 1. Zero-initialize histogram array: hist[0..nbins-1] = 0 */
    movq    %rdx, %r8                 # r8 = nbins (counter)
    xorl    %eax, %eax                # rax = 0 (value to store)
    movq    %rcx, %r9                 # r9 = hist pointer (advances)
    testq   %r8, %r8
    jle     .Lzero_done               # nbins >= 1 by contract, but be safe
.Lzero_vec:
    cmpq    $4, %r8
    jl      .Lzero_scalar
    vmovdqu %ymm0, (%r9)              # store 4 x 64-bit zeros (32 bytes)
    addq    $32, %r9
    subq    $4, %r8
    jmp     .Lzero_vec
.Lzero_scalar:
    testq   %r8, %r8
    je      .Lzero_done
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jmp     .Lzero_scalar
.Lzero_done:

    /* 2. Main histogram loop: for each data[i], do hist[data[i]]++ */
    movq    %rdi, %r8                 # r8 = n (remaining elements)
    testq   %r8, %r8
    je      .Lhist_return

.Lhist_vec_loop:
    cmpq    $4, %r8
    jl      .Lhist_scalar_loop

    /* Load 4 indices from data */
    vmovdqu (%rsi), %ymm0             # load 4 x 64-bit indices
    addq    $32, %rsi                 # advance data pointer

    /* Extract each 64-bit index to a general-purpose register */
    vmovq   %xmm0, %rax               # index 0 (low 64 bits of ymm0)
    vpextrq $1, %xmm0, %rdx           # index 1 (bits 63:127)
    vpextrq $2, %xmm0, %r9            # index 2 (bits 127:191)
    vpextrq $3, %xmm0, %r10           # index 3 (bits 191:255)

    /* Increment hist[idx] for each index.
     * Address = hist_base + idx * 8. Use (%rcx, %reg, 8) addressing. */
    incq    (%rcx, %rax, 8)
    incq    (%rcx, %rdx, 8)
    incq    (%rcx, %r9, 8)
    incq    (%rcx, %r10, 8)

    subq    $4, %r8
    jmp     .Lhist_vec_loop

    /* Scalar tail for remaining 1-3 elements */
.Lhist_scalar_loop:
    testq   %r8, %r8
    je      .Lhist_return
    movq    (%rsi), %rax              # load index
    addq    $8, %rsi                  # advance data pointer
    incq    (%rcx, %rax, 8)           # hist[index]++
    decq    %r8
    jmp     .Lhist_scalar_loop

.Lhist_return:
    ret
.size histogram, .-histogram
