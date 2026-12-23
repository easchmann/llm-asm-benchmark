.section .text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)

    # Save hist base pointer in r9
    movq    %rcx, %r9

    # Zero the histogram array using 256-bit AVX stores (4 longs per store)
    vxorps  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    movq    %rdx, %rax                   # rax = nbins
    shrq    $2, %rax                     # rax = nbins / 4 (number of 256-bit stores)
    testq   %rax, %rax
    jz      1f                           # if zero, skip vector loop

    movq    %r9, %r8                     # r8 = current write pointer
0:  vmovdqu %ymm0, (%r8)                 # store 4 zeros (unaligned)
    addq    $32, %r8                     # advance by 32 bytes (4 * 8)
    decq    %rax
    jnz     0b

1:  # Handle remaining 1-3 elements with scalar stores
    andq    $3, %rdx                     # rdx = nbins % 4
    testq   %rdx, %rdx
    jz      2f                           # if zero, skip scalar loop

    movq    %rdx, %rcx                   # rcx = remaining count
    xorq    %rax, %rax                   # rax = 0
0:  movq    %rax, (%r8)                  # store zero
    addq    $8, %r8
    decq    %rcx
    jnz     0b

2:  # Main histogram loop: for each data element, increment hist[data[i]]
    testq   %rdi, %rdi
    jz      done                         # if n == 0, nothing to do (though n>=1 per spec)

    # rdi = n (loop counter)
    # rsi = data pointer
    # r9  = hist base pointer
0:  movq    (%rsi), %rdx                 # load data[i] (index)
    addq    $8, %rsi                     # advance data pointer
    incq    (%r9, %rdx, 8)               # hist[index]++
    decq    %rdi
    jnz     0b

done:
    vzeroupper                           # clean up AVX state
    ret

.size histogram, .-histogram
