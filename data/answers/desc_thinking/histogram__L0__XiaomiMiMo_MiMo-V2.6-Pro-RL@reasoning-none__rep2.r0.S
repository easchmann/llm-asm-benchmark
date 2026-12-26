    .globl histogram
    .text
    .align 16, 0x90
    .type histogram, @function
histogram:
    # Args:
    # %rdi: n
    # %rsi: data
    # %rdx: nbins
    # %rcx: hist

    vpxor   %ymm8, %ymm8, %ymm8   # Zero register (ymm8 = 0)

    # -----------------------------------------------------------
    # Part 1: Initialize hist to 0
    # -----------------------------------------------------------
    movq    %rdx, %r9
    andq    $-4, %r9
    jz      .init_tail

    movq    %r9, %r8
    xorl    %eax, %eax
.loop_init_vec:
    vmovdqu %ymm8, (%rcx,%rax,8)
    addq    $32, %rax
    cmpq    %rax, %r8
    ja      .loop_init_vec

.init_tail:
    cmpq    %rdx, %r9
    jae     .init_done

    # Handle remaining 1-3 bins
    vmovdqu %ymm8, (%rcx,%r9,8)    # Safe write (16 bytes past end)

.init_done:
    # -----------------------------------------------------------
    # Part 2: Compute Histogram
    # -----------------------------------------------------------
    testq   %rdi, %rdi
    jz      .done

    # Keep original n in r9 for tail calculation
    movq    %rdi, %r9               # r9 = n
    shrq    $2, %rdi                # n = n / 4
    je      .tail

.loop_hist:
    # Load first 2 elements (xmm1) and second 2 elements (xmm2) interleaved
    # to maximize data cache utilization and hide latency
    vmovdqu (%rsi), %ymm1          # Load data[i..i+3] (lower 128 used)
    vmovdqu 32(%rsi), %ymm2        # Load data[i+4..i+7] (lower 128 used) - Prefetching data

    vpextrq $0, %xmm1, %rax
    vpextrq $1, %xmm1, %rdx
    vpextrq $0, %xmm2, %r8
    vpextrq $1, %xmm2, %r11

    addq    $1, (%rcx,%rax,8)
    addq    $1, (%rcx,%rdx,8)
    addq    $1, (%rcx,%r8,8)
    addq    $1, (%rcx,%r11,8)

    addq    $64, %rsi
    decq    %rdi
    jnz     .loop_hist

.tail:
    # Calculate remaining elements (n % 4)
    andl    $3, %r9d
    jz      .done

.loop_tail:
    movq    (%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %r9
    jnz     .loop_tail

.done:
    vzeroupper
    ret
