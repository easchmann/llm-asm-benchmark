.section .text
.globl histogram
.type histogram, @function
histogram:
    # Function: void histogram(long n, const long *data, long nbins, long *hist)
    # Arguments per System V AMD64 ABI:
    #   RDI = n        (number of data elements)
    #   RSI = data     (pointer to input array)
    #   RDX = nbins    (number of bins)
    #   RCX = hist     (pointer to output histogram array)

    # Save callee-saved registers we will modify: RBX, RBP, R12, R13, R14, R15
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Initialize bins to zero (vectorized with AVX2)
    movq    %rdx, %rbx        # RBX = nbins
    movq    %rcx, %r12        # R12 = hist
    testq   %rbx, %rbx
    jle     .L_init_done      # nbins >= 1 per spec, but safety check

    # Use YMM registers (256-bit = 4 x 64-bit elements) for zeroing
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rbp        # RBP = remaining bins
    shrq    $2, %rbp          # RBP = nbins / 4 (number of full vectors)
    testq   %rbp, %rbp
    jz      .L_init_remainder

.L_init_vector_loop:
    vmovdqu %ymm0, (%r12)     # Store 4 zero bins (unaligned store)
    addq    $32, %r12         # Advance hist pointer by 32 bytes (4 * 8)
    decq    %rbp
    jnz     .L_init_vector_loop

.L_init_remainder:
    andq    $3, %rbx          # RBX = nbins % 4 (remaining bins 0-3)
    jz      .L_init_done
    leaq    (%r12,%rbx,8), %r13  # R13 = end of remainder region
.L_init_scalar_loop:
    movq    $0, (%r12)        # Zero remaining bins
    addq    $8, %r12
    cmpq    %r13, %r12
    jne     .L_init_scalar_loop

.L_init_done:
    # Main histogram computation loop
    movq    %rdi, %rbp        # RBP = n (loop counter)
    movq    %rsi, %r13        # R13 = data pointer
    movq    %rcx, %r12        # R12 = hist pointer (reset)
    testq   %rbp, %rbp
    jle     .L_main_done      # n >= 1 per spec

    # Process data elements one by one
    # Could unroll this loop, but kept simple for correctness with arbitrary indices
.L_main_loop:
    movq    (%r13), %rax      # Load data[i] (bin index)
    addq    $8, %r13          # Advance data pointer
    incq    (%r12,%rax,8)     # hist[data[i]]++
    decq    %rbp
    jnz     .L_main_loop

.L_main_done:
    # Clean up YMM state for ABI compliance (AVX to SSE transition)
    vzeroupper

    # Restore callee-saved registers in reverse order
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
