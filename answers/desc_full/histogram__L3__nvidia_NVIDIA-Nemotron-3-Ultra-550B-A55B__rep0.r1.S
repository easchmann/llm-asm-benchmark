.section .text
.globl histogram
.type histogram, @function

histogram:
    # ---------------------------------------------------------
    # System V AMD64 ABI arguments:
    #   RDI = n (number of data elements)
    #   RSI = data (input array)
    #   RDX = nbins (number of histogram bins)
    #   RCX = hist (output histogram array)
    # ---------------------------------------------------------

    # Save callee-saved register we will use for loop counter
    push    %rbx

    # ---------------------------------------------------------
    # Zero-initialize histogram array: hist[0..nbins-1] = 0
    # ---------------------------------------------------------
    vxorps  %ymm0, %ymm0, %ymm0          # YMM0 = 4 x 64-bit zeros
    xor     %rax, %rax                    # rax = element index
    mov     %rdx, %r8                     # r8 = nbins
    shr     $2, %r8                       # r8 = nbins / 4 (vector iterations)
    test    %r8, %r8
    jz      1f                            # Skip vector loop if nbins < 4

0:  # Vector zeroing loop (4 elements per iteration)
    vmovdqu %ymm0, (%rcx, %rax, 8)        # Store 4 zeros
    add     $4, %rax                      # Advance index by 4
    dec     %r8
    jnz     0b

1:  # Scalar zeroing for remainder (nbins % 4 elements)
    mov     %rdx, %r8
    and     $3, %r8                       # r8 = nbins % 4
    test    %r8, %r8
    jz      2f

3:
    movq    $0, (%rcx, %rax, 8)           # Store single zero
    inc     %rax
    dec     %r8
    jnz     3b

    # ---------------------------------------------------------
    # Main histogram loop: for each data[i], hist[data[i]]++
    # ---------------------------------------------------------
2:
    xor     %rax, %rax                    # Reset data index to 0
    mov     %rdi, %rbx                    # rbx = n
    shr     $2, %rbx                      # rbx = n / 4 (unrolled iterations)
    test    %rbx, %rbx
    jz      4f                            # Skip unrolled loop if n < 4

5:  # Unrolled loop (4 elements per iteration)
    # Load 4 indices from data
    mov     (%rsi, %rax, 8), %r9
    mov     8(%rsi, %rax, 8), %r10
    mov     16(%rsi, %rax, 8), %r11
    mov     24(%rsi, %rax, 8), %r8        # r8 reused as temp (loop counter in rbx)

    # Increment corresponding histogram bins
    addq    $1, (%rcx, %r9, 8)
    addq    $1, (%rcx, %r10, 8)
    addq    $1, (%rcx, %r11, 8)
    addq    $1, (%rcx, %r8, 8)

    add     $4, %rax                      # Advance data index by 4
    dec     %rbx                          # Decrement loop counter
    jnz     5b

4:  # Scalar loop for remainder (n % 4 elements)
    mov     %rdi, %r8
    and     $3, %r8                       # r8 = n % 4
    test    %r8, %r8
    jz      6f

7:
    mov     (%rsi, %rax, 8), %r9
    addq    $1, (%rcx, %r9, 8)
    inc     %rax
    dec     %r8
    jnz     7b

6:
    vzeroupper                            # Clean up AVX state before returning
    pop     %rbx                          # Restore callee-saved register
    ret

.size histogram, .-histogram
