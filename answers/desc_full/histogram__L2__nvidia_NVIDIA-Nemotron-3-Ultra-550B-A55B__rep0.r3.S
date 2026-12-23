# histogram.S
# void histogram(long n, const long *data, long nbins, long *hist)
# Computes histogram of 64-bit integers.
# System V AMD64 ABI, GNU Assembler, AT&T syntax.
# Scalar implementation with loop unrolling (4x).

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

    # Save hist base pointer in R8 (caller-saved)
    movq    %rcx, %r8

    # --- Zero histogram array (scalar unrolled 4x) ---
    movq    %rdx, %rcx        # RCX = nbins
    testq   %rcx, %rcx
    jz      .L_main_loop      # nbins >= 1 per problem, but safe

    # Use R9 as pointer for zeroing
    movq    %r8, %r9
    movq    $0, %rax          # zero value

    # Unrolled zeroing: 4 elements per iteration
    movq    %rcx, %r10
    shrq    $2, %r10          # R10 = nbins / 4
    testq   %r10, %r10
    jz      .L_zero_remainder

.L_zero_vector:
    movq    %rax, (%r9)
    movq    %rax, 8(%r9)
    movq    %rax, 16(%r9)
    movq    %rax, 24(%r9)
    addq    $32, %r9
    decq    %r10
    jnz     .L_zero_vector

.L_zero_remainder:
    andq    $3, %rcx          # RCX = nbins % 4
    jz      .L_main_loop

.L_zero_scalar:
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %rcx
    jnz     .L_zero_scalar

    # --- Main histogram loop (unrolled 4x) ---
.L_main_loop:
    movq    %rdi, %rcx        # RCX = n
    testq   %rcx, %rcx
    jz      .L_done

    movq    %rcx, %r10
    shrq    $2, %r10          # R10 = n / 4 (loop counter)
    testq   %r10, %r10
    jz      .L_scalar_loop

.L_vector_loop:
    # Load 4 data values into caller-saved registers
    movq    (%rsi), %rax      # data[0]
    movq    8(%rsi), %r9      # data[1]
    movq    16(%rsi), %rcx    # data[2]
    movq    24(%rsi), %r11    # data[3]

    addq    $32, %rsi         # Advance data pointer by 4 elements

    # Increment corresponding histogram bins using R8 as base
    incq    (%r8, %rax, 8)
    incq    (%r8, %r9, 8)
    incq    (%r8, %rcx, 8)
    incq    (%r8, %r11, 8)

    decq    %r10              # Decrement loop counter (R10)
    jnz     .L_vector_loop

    # Handle remaining 0-3 elements
.L_scalar_loop:
    movq    %rdi, %rcx
    andq    $3, %rcx          # RCX = n % 4
    jz      .L_done

.L_scalar:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%r8, %rax, 8)
    decq    %rcx
    jnz     .L_scalar

.L_done:
    ret

.size histogram, .-histogram
