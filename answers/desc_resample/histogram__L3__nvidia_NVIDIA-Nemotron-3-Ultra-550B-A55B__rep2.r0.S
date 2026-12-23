.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments:
    #   rdi = n (number of data elements)
    #   rsi = data (const long*)
    #   rdx = nbins (number of histogram bins)
    #   rcx = hist (long* output)

    # Zero-initialize hist array using 256-bit stores (4 longs per iteration)
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rcx, %r8                    # r8 = hist pointer
    mov     %rdx, %r9                    # r9 = nbins
    shr     $2, %r9                      # number of 4-element chunks
    jz      1f                           # skip vector loop if nbins < 4
2:
    vmovdqu %ymm0, (%r8)                 # store 4 zeros
    add     $32, %r8                     # advance pointer by 4*8 = 32 bytes
    dec     %r9
    jnz     2b
1:
    and     $3, %rdx                     # remainder bins (0-3)
    jz      3f
4:
    movq    $0, (%r8)                    # scalar zero for remainder
    add     $8, %r8
    dec     %rdx
    jnz     4b

3:
    # Main histogram loop: process data in chunks of 4 elements
    mov     %rsi, %r8                    # r8 = data pointer
    mov     %rdi, %r9                    # r9 = n
    mov     %rcx, %r10                   # r10 = hist base pointer

    mov     %r9, %r11
    shr     $2, %r11                     # number of 4-element iterations
    jz      5f
6:
    # Load 4 data elements and increment corresponding histogram bins
    mov     (%r8), %rax
    incq    (%r10, %rax, 8)
    mov     8(%r8), %rax
    incq    (%r10, %rax, 8)
    mov     16(%r8), %rax
    incq    (%r10, %rax, 8)
    mov     24(%r8), %rax
    incq    (%r10, %rax, 8)

    add     $32, %r8                     # advance data pointer by 4*8 = 32 bytes
    dec     %r11
    jnz     6b

5:
    # Process remaining 0-3 elements
    and     $3, %r9
    jz      7f
8:
    mov     (%r8), %rax
    incq    (%r10, %rax, 8)
    add     $8, %r8
    dec     %r9
    jnz     8b

7:
    vzeroupper                           # clean up AVX state before return
    ret
.size histogram, .-histogram
