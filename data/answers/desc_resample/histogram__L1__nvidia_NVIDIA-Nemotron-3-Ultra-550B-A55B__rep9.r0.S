.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero the histogram array
    xorl    %eax, %eax           # zero for scalar stores
    vxorpd  %ymm0, %ymm0, %ymm0  # zero YMM0 (AVX)
    movq    %rdx, %r8            # r8 = nbins
    movq    %rcx, %r9            # r9 = hist pointer
    # Vector zeroing: 4 elements per iteration (32 bytes)
    movq    %r8, %r10
    shrq    $2, %r10             # r10 = nbins / 4
    testq   %r10, %r10
    jz      .Lzero_scalar
.Lzero_vec:
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    decq    %r10
    jnz     .Lzero_vec
.Lzero_scalar:
    andq    $3, %r8              # r8 = nbins % 4
    jz      .Lzero_done
.Lzero_scalar_loop:
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .Lzero_scalar_loop
.Lzero_done:

    # Count elements
    movq    %rdi, %r8            # r8 = n
    movq    %rsi, %r9            # r9 = data pointer
    movq    %rcx, %r10           # r10 = hist pointer
    # Unroll by 4
    movq    %r8, %r11
    shrq    $2, %r11             # r11 = n / 4
    jz      .Lcount_remainder
.Lcount_loop4:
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
    jnz     .Lcount_loop4
.Lcount_remainder:
    andq    $3, %r8              # r8 = n % 4
    jz      .Lcount_done
.Lcount_loop1:
    movq    (%r9), %rax
    incq    (%r10, %rax, 8)
    addq    $8, %r9
    decq    %r8
    jnz     .Lcount_loop1
.Lcount_done:
    vzeroupper                   # clear upper YMM state
    ret
.size histogram, .-histogram
