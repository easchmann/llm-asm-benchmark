.section .text
.globl histogram
.type histogram, @function
histogram:
    /* Zero the histogram array using AVX2 for the bulk, scalar for remainder */
    vxorps  %ymm0, %ymm0, %ymm0        # ymm0 = 0
    mov     %rcx, %r8                  # r8 = hist pointer
    mov     %rdx, %r9                  # r9 = nbins
    shr     $2, %r9                    # r9 = nbins / 4 (number of 4-element chunks)
    test    %r9, %r9
    jz      1f                         # skip vector loop if nbins < 4
2:
    vmovdqu %ymm0, (%r8)               # store 4 zeros (32 bytes)
    add     $32, %r8
    dec     %r9
    jnz     2b
1:
    /* Scalar remainder for nbins % 4 elements */
    and     $3, %rdx                   # rdx = nbins % 4
    test    %rdx, %rdx
    jz      3f
    xor     %rax, %rax
4:
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %rdx
    jnz     4b

    /* Count occurrences */
3:
    mov     %rsi, %r8                  # r8 = data pointer
    mov     %rdi, %r9                  # r9 = n
    test    %r9, %r9
    jz      5f
6:
    mov     (%r8), %rax                # load value from data
    add     $8, %r8
    incq    (%rcx, %rax, 8)            # hist[value]++
    dec     %r9
    jnz     6b
5:
    ret
.size histogram, .-histogram
