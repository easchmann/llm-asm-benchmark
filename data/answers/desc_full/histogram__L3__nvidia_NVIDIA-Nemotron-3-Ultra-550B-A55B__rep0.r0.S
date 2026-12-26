.section .text
.globl histogram
.type histogram, @function

histogram:
    # ---------------------------------------------------------
    # Zero-initialize the histogram array (hist[0..nbins-1] = 0)
    # Arguments:
    #   rdi = n (unused here)
    #   rsi = data (unused here)
    #   rdx = nbins
    #   rcx = hist (base address)
    # ---------------------------------------------------------
    vxorps  %ymm0, %ymm0, %ymm0          # YMM0 = 0 (4 x 64-bit zeros)
    xor     %rax, %rax                    # rax = element index (0)
    mov     %rdx, %r8                     # r8 = nbins
    shr     $2, %r8                       # r8 = nbins / 4 (number of 256-bit chunks)
    test    %r8, %r8
    jz      1f                            # Skip vector loop if nbins < 4

0:  # Vector zeroing loop (4 elements per iteration)
    vmovdqu %ymm0, (%rcx, %rax, 8)        # Store 4 zeros to hist[rax..rax+3]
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
    #   rdi = n
    #   rsi = data
    #   rcx = hist
    #   rax = current index (starts at 0)
    # ---------------------------------------------------------
2:
    mov     %rdi, %r8                     # r8 = n
    shr     $2, %r8                       # r8 = n / 4 (unroll factor 4)
    test    %r8, %r8
    jz      4f                            # Skip unrolled loop if n < 4

5:  # Unrolled loop (4 elements per iteration)
    # Load 4 indices from data
    mov     (%rsi, %rax, 8), %r9
    mov     8(%rsi, %rax, 8), %r10
    mov     16(%rsi, %rax, 8), %r11
    mov     24(%rsi, %rax, 8), %r8        # Reuse r8 as temp (loop counter reloaded later)

    # Increment corresponding histogram bins
    addq    $1, (%rcx, %r9, 8)
    addq    $1, (%rcx, %r10, 8)
    addq    $1, (%rcx, %r11, 8)
    addq    $1, (%rcx, %r8, 8)

    add     $4, %rax                      # Advance data index by 4
    mov     %rdi, %r8                     # Reload n
    shr     $2, %r8                       # Recompute loop counter (n/4 - iterations_done)
    sub     %rax, %r8                     # r8 = (n/4) - (rax/4)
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
    ret

.size histogram, .-histogram
