.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero out hist array (nbins in %rdx, hist in %rcx)
    movq    %rdx, %r8            # %r8 = nbins
    movq    %rcx, %r9            # %r9 = hist pointer
    vxorps  %ymm0, %ymm0, %ymm0  # %ymm0 = 0
    movq    %r8, %r10
    shrq    $2, %r10             # %r10 = nbins / 4
    testq   %r10, %r10
    jz      .L_zero_remainder
.L_zero_vector_loop:
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    decq    %r10
    jnz     .L_zero_vector_loop
.L_zero_remainder:
    andq    $3, %r8              # %r8 = nbins % 4
    jz      .L_zero_done
.L_zero_scalar_loop:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .L_zero_scalar_loop
.L_zero_done:

    # Histogram loop (n in %rdi, data in %rsi, hist base in %rcx)
    movq    %rdi, %r8            # %r8 = n
    movq    %rsi, %r9            # %r9 = data pointer
    movq    %rcx, %r10           # %r10 = hist base
    movq    %r8, %r11
    shrq    $2, %r11             # %r11 = n / 4
    testq   %r11, %r11
    jz      .L_histo_remainder
.L_histo_loop4:
    movq    (%r9), %rax
    movq    8(%r9), %rcx
    movq    16(%r9), %rdx
    movq    24(%r9), %rsi
    incq    (%r10, %rax, 8)
    incq    (%r10, %rcx, 8)
    incq    (%r10, %rdx, 8)
    incq    (%r10, %rsi, 8)
    addq    $32, %r9
    decq    %r11
    jnz     .L_histo_loop4
.L_histo_remainder:
    andq    $3, %r8              # %r8 = n % 4
    jz      .L_histo_done
.L_histo_scalar_loop:
    movq    (%r9), %rax
    incq    (%r10, %rax, 8)
    addq    $8, %r9
    decq    %r8
    jnz     .L_histo_scalar_loop
.L_histo_done:
    ret
.size histogram, .-histogram
