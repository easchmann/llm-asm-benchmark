# histogram.S
# void histogram(long n, const long *data, long nbins, long *hist)
# Computes histogram of 64-bit integers.
# System V AMD64 ABI, GNU Assembler, AT&T syntax.
# Uses AVX2 for zeroing, scalar unrolled loop for counting.

.text
.globl histogram
.type histogram, @function
.align 16
histogram:
    # Arguments per System V AMD64 ABI:
    # RDI = n (number of elements)
    # RSI = data (input array pointer)
    # RDX = nbins (number of histogram bins)
    # RCX = hist (output histogram pointer)

    # Save hist base pointer in R8 (caller-saved, but we don't call functions)
    movq    %rcx, %r8

    # --- Zero histogram array using AVX2 (32 bytes / 4 longs per iteration) ---
    vxorpd  %ymm0, %ymm0, %ymm0       # Zero YMM0 register
    
    # Use RCX as counter for vector zeroing
    movq    %rdx, %rcx                # RCX = nbins
    shrq    $2, %rcx                  # RCX = nbins / 4
    testq   %rcx, %rcx
    jz      .L_zero_remainder

    # Use R9 as temporary pointer for zeroing
    movq    %r8, %r9                  # R9 = hist base

.L_zero_vector:
    vmovdqu %ymm0, (%r9)              # Store 4 zeros (unaligned safe)
    addq    $32, %r9                  # Advance pointer by 32 bytes
    decq    %rcx
    jnz     .L_zero_vector

.L_zero_remainder:
    movq    %rdx, %rcx                # RCX = nbins
    andq    $3, %rcx                  # RCX = nbins % 4
    jz      .L_main_loop

.L_zero_scalar:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %rcx
    jnz     .L_zero_scalar

    # --- Main histogram loop (unrolled 4x) ---
.L_main_loop:
    # RDI = n, RSI = data, R8 = hist_base
    movq    %rdi, %rcx                # RCX = n
    shrq    $2, %rcx                  # RCX = n / 4
    testq   %rcx, %rcx
    jz      .L_scalar_loop

.L_vector_loop:
    # Prefetch next cache line (64 bytes = 8 elements ahead)
    prefetcht0 64(%rsi)

    # Load 4 data values
    movq    (%rsi), %rax
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11

    addq    $32, %rsi                 # Advance data pointer by 4 elements

    # Increment corresponding histogram bins using R8 as base
    incq    (%r8, %rax, 8)
    incq    (%r8, %r9, 8)
    incq    (%r8, %r10, 8)
    incq    (%r8, %r11, 8)

    decq    %rcx
    jnz     .L_vector_loop

    # Handle remaining 0-3 elements
.L_scalar_loop:
    movq    %rdi, %rcx                # RCX = n
    andq    $3, %rcx                  # RCX = n % 4
    jz      .L_done

.L_scalar:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%r8, %rax, 8)
    decq    %rcx
    jnz     .L_scalar

.L_done:
    vzeroupper                        # Clean AVX upper state for caller
    ret

.size histogram, .-histogram
