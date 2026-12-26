    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Register usage:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)
    # rax = running prefix sum (vectorized accumulation across columns)
    # r11 = loop index i

    # Check if n is small enough to process with vectors (n < 4)
    cmpq    $4, %rdi
    jl      .Lscalar_tail

    # Check if n is large enough for the 256-bit (AVX) loop (n >= 16)
    cmpq    $16, %rdi
    jl      .Lscalar_start

    # --- AVX2 Loop ---
    # We process 16 elements per iteration.
    xorq    %r11, %r11              # i = 0
    vpxor   %ymm0, %ymm0, %ymm0     # S0 = 0
    vpxor   %ymm1, %ymm1, %ymm1     # S1 = 0
    vpxor   %ymm2, %ymm2, %ymm2     # S2 = 0
    vpxor   %ymm3, %ymm3, %ymm3     # S3 = 0

    # Calculate end pointer for the AVX loop
    movq    %rdi, %r8
    subq    $15, %r8                # r8 = n - 15
    leaq    (%rsi, %r8, 8), %r8     # r8 = a + (n-15)*8 (end pointer)

    movq    %rsp, %r9               # save stack pointer (maintain alignment)

.Lavx_loop:
    # Load 16 longs (128 bytes)
    vmovdqu (%rsi, %r11, 8), %ymm4
    vmovdqu 32(%rsi, %r11, 8), %ymm5
    vmovdqu 64(%rsi, %r11, 8), %ymm6
    vmovdqu 96(%rsi, %r11, 8), %ymm7

    # Update column accumulators
    vpaddq  %ymm4, %ymm0, %ymm0
    vpaddq  %ymm5, %ymm1, %ymm1
    vpaddq  %ymm6, %ymm2, %ymm2
    vpaddq  %ymm7, %ymm3, %ymm3

    # Block sums: B0=S0, B1=S0+S1, B2=S0+S1+S2, B3=S0+S1+S2+S3
    vpaddq  %ymm1, %ymm0, %ymm8
    vpaddq  %ymm2, %ymm8, %ymm9
    vpaddq  %ymm3, %ymm9, %ymm10

    /* --- Displaced Prefix Sums for lane j --- */
    # First element of each block is simply the Block Sum.
    vmovdqu %ymm0, %ymm12
    vmovdqu %ymm8, %ymm13
    vmovdqu %ymm9, %ymm14
    vmovdqu %ymm10, %ymm15

    # Iterate for j = 1 to 3 to compute the rest of the lanes
    movq    $3, %r10

.Lavx_inner:
    # Shift accumulators right by 1 lane (add 16-byte zero at front)
    vperm2i128 $0x81, %ymm0, %ymm0, %ymm11 # Low 128 = High 128 of ymm0
    vpxor   %ymm0, %ymm0, %ymm0            # Zero the top 128 bits

    vperm2i128 $0x81, %ymm8, %ymm8, %ymm0
    vpxor   %ymm8, %ymm8, %ymm8

    vperm2i128 $0x81, %ymm9, %ymm9, %ymm8
    vpxor   %ymm9, %ymm9, %ymm9

    vperm2i128 $0x81, %ymm10, %ymm10, %ymm9
    vpxor   %ymm10, %ymm10, %ymm10

    vpaddq  %ymm0, %ymm11, %ymm12
    vpaddq  %ymm8, %ymm12, %ymm13
    vpaddq  %ymm9, %ymm13, %ymm14
    vpaddq  %ymm10, %ymm14, %ymm15

    decq    %r10
    jnz     .Lavx_inner

    # Store 16 results
    vmovdqu %ymm12, (%rdx, %r11, 8)
    vmovdqu %ymm13, 32(%rdx, %r11, 8)
    vmovdqu %ymm14, 64(%rdx, %r11, 8)
    vmovdqu %ymm15, 96(%rdx, %r11, 8)

    addq    $16, %r11
    # Compare current pointer (rsi + r11*8) with end pointer (r8)
    leaq    (%rsi, %r11, 8), %rax
    cmpq    %r8, %rax
    jl      .Lavx_loop

    # Update scalar register rax with the final sum of all columns
    vextracti128 $1, %ymm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vperm2i128 $0x81, %ymm0, %ymm0, %ymm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpsrldq $8, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vmovq   %xmm0, %rax

    # Restore stack pointer (though we didn't move it, just for safety/reset)
    movq    %r9, %rsp

    # rax now holds the complete prefix sum up to i=r11
    jmp     .Lscalar_tail

.Lscalar_start:
    # n is between 4 and 15, or we jumped here. Initialize sum to 0.
    xorq    %rax, %rax

.Lscalar_tail:
    # Process remaining elements one by one (or all if n < 4)
    cmpq    %rdi, %r11
    jge     .Lend

.Lscalar_loop:
    addq    (%rsi, %r11, 8), %rax
    movq    %rax, (%rdx, %r11, 8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lscalar_loop

.Lend:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
