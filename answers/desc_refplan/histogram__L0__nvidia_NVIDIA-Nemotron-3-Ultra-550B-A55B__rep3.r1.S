.section .text
.globl histogram
.type histogram, @function
histogram:
    /* System V AMD64 calling convention:
     * rdi = n (number of data elements)
     * rsi = data (input array)
     * rdx = nbins (number of histogram bins)
     * rcx = hist (output histogram array)
     */

    /* ------------------------------------------------------------
     * Loop 1: Zero-initialize hist[0 .. nbins-1]
     * ----------------------------------------------------------*/
    vxorps  %ymm0, %ymm0, %ymm0       # ymm0 = 4 x 64-bit zeros
    xor     %rax, %rax                # rax = bin index = 0
    mov     %rdx, %r8                 # r8 = nbins
    sub     $4, %r8                   # r8 = nbins - 4 (max start index for vector store)
    jl      .Lzero_scalar             # if nbins < 4, skip vector loop

.Lzero_vector:
    vmovdqu %ymm0, (%rcx, %rax, 8)    # store 4 zeros (unaligned safe)
    add     $4, %rax                  # advance by 4 bins
    cmp     %r8, %rax                 # rax <= nbins - 4 ?
    jle     .Lzero_vector             # if yes, continue

.Lzero_scalar:
    cmp     %rdx, %rax                # handle remaining 0..3 bins
    jge     .Lzero_done
    movq    $0, (%rcx, %rax, 8)
    inc     %rax
    jmp     .Lzero_scalar

.Lzero_done:

    /* ------------------------------------------------------------
     * Loop 2: hist[data[i]]++ for i = 0 .. n-1
     * ----------------------------------------------------------*/
    xor     %rax, %rax                # rax = i = 0
    test    %rdi, %rdi                # n >= 1 guaranteed by spec
    jle     .Lcount_done

.Lcount_loop:
    mov     (%rsi, %rax, 8), %r8      # r8 = data[i]
    incq    (%rcx, %r8, 8)            # hist[data[i]]++
    inc     %rax
    cmp     %rdi, %rax
    jne     .Lcount_loop

.Lcount_done:
    ret
.size histogram, .-histogram
