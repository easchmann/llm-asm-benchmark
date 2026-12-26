.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero-initialize hist array
    # RDI = n, RSI = data, RDX = nbins, RCX = hist
    mov     %rcx, %r8              # Save hist base pointer in R8 (caller-saved)
    mov     %rdx, %r9              # R9 = nbins
    shr     $2, %r9                # R9 = nbins / 4 (number of 32-byte chunks)
    vxorps  %ymm0, %ymm0, %ymm0    # Zero YMM0

    test    %r9, %r9
    jz      1f                     # Jump if no full chunks

2:  vmovdqu %ymm0, (%rcx)          # Store 4 zeros (32 bytes)
    add     $32, %rcx              # Advance pointer
    dec     %r9
    jnz     2b

1:  and     $3, %rdx               # RDX = nbins % 4 (remainder count)
    jz      3f                     # Jump if no remainder

4:  movq    $0, (%rcx)             # Scalar zeroing for remainder
    add     $8, %rcx
    dec     %rdx
    jnz     4b

    # Main histogram loop
3:  mov     %rdi, %r10             # R10 = n (loop counter)
    test    %r10, %r10
    jz      5f                     # Exit if n == 0 (though n >= 1 per spec)

    # Unrolled loop (4 iterations)
6:  cmp     $3, %r10
    jb      7f                     # Jump to remainder loop if < 4 left

    mov     (%rsi), %rax           # Load data[i]
    incq    (%r8, %rax, 8)         # hist[data[i]]++
    mov     8(%rsi), %rax          # Load data[i+1]
    incq    (%r8, %rax, 8)         # hist[data[i+1]]++
    mov     16(%rsi), %rax         # Load data[i+2]
    incq    (%r8, %rax, 8)         # hist[data[i+2]]++
    mov     24(%rsi), %rax         # Load data[i+3]
    incq    (%r8, %rax, 8)         # hist[data[i+3]]++

    add     $32, %rsi              # Advance data pointer by 4 elements
    sub     $4, %r10               # Decrement counter by 4
    jmp     6b

    # Remainder loop (1-3 iterations)
7:  test    %r10, %r10
    jz      5f
    mov     (%rsi), %rax
    incq    (%r8, %rax, 8)
    add     $8, %rsi
    dec     %r10
    jnz     7b

5:  vzeroupper                     # Clean up AVX state for SSE compatibility
    ret
.size histogram, .-histogram
