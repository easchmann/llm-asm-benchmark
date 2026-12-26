.file "histogram.S"
.text
.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    # RDI = n (number of elements)
    # RSI = data (const long *)
    # RDX = nbins (number of bins)
    # RCX = hist (long *)

    # 1. Zero-initialize hist[0..nbins-1]
    # Use AVX2 (YMM) stores to zero 4 longs (32 bytes) per instruction.
    testq   %rdx, %rdx
    jz      .L_main_loop_entry          # nbins >= 1 per spec, but safe guard

    vxorpd  %ymm0, %ymm0, %ymm0         # Zero vector register
    xorl    %eax, %eax                  # Index = 0
    movq    %rdx, %r8                   # R8 = nbins
    shrq    $2, %r8                     # R8 = nbins / 4 (vector iterations)
    testq   %r8, %r8
    jz      .L_zero_remainder

.L_zero_vector:
    vmovdqu %ymm0, (%rcx,%rax,8)        # Store 4 zeros
    addq    $4, %rax
    decq    %r8
    jnz     .L_zero_vector

.L_zero_remainder:
    andq    $3, %rdx                    # RDX = nbins % 4
    jz      .L_main_loop_entry
.L_zero_scalar:
    movq    $0, (%rcx,%rax,8)           # Scalar store for remainder
    incq    %rax
    decq    %rdx
    jnz     .L_zero_scalar

.L_main_loop_entry:
    # 2. Main histogram loop: for i in 0..n-1: hist[data[i]]++
    # Unroll 4x to reduce loop overhead. Use scalar loads/stores (scatter).
    movq    %rdi, %r9                   # R9 = n (loop counter)
    testq   %r9, %r9
    jz      .L_done                     # n >= 1 per spec

    movq    %r9, %r8
    shrq    $2, %r8                     # R8 = n / 4
    testq   %r8, %r8
    jz      .L_main_scalar

.L_main_vector:
    # Prefetch next data cache line (64 bytes = 8 longs ahead)
    prefetcht0 64(%rsi)

    # Load 4 indices and increment corresponding bins
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)

    movq    8(%rsi), %r10
    incq    (%rcx,%r10,8)

    movq    16(%rsi), %r11
    incq    (%rcx,%r11,8)

    movq    24(%rsi), %rax
    incq    (%rcx,%rax,8)

    addq    $32, %rsi                   # Advance data pointer by 4 * 8 bytes
    decq    %r8
    jnz     .L_main_vector

.L_main_scalar:
    andq    $3, %r9                     # R9 = n % 4
    jz      .L_done

.L_main_scalar_loop:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %r9
    jnz     .L_main_scalar_loop

.L_done:
    vzeroupper                          # Clear upper YMM state for SSE compatibility
    ret

.size histogram, .-histogram
