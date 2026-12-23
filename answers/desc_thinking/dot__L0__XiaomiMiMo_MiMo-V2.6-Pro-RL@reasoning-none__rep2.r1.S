.text
.globl dot
dot:
    # %rdi = long n
    # %rsi = const double *x
    # %rdx = const double *y

    # Zero out accumulators using SSE2 movsd + xorps on xmm registers
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1

    # Check if we have at least 8 elements
    cmpq $8, %rdi
    jl .L_vector_tail

    # Set up loop counter for blocks of 8
    movq %rdi, %rcx
    shrq $3, %rcx   # number of 8-element blocks

.L_vector_loop:
    movupd (%rsi), %xmm2
    movupd (%rdx), %xmm3
    mulpd %xmm2, %xmm3
    addpd %xmm3, %xmm0

    movupd 16(%rsi), %xmm2
    movupd 16(%rdx), %xmm3
    mulpd %xmm2, %xmm3
    addpd %xmm3, %xmm1

    movupd 32(%rsi), %xmm2
    movupd 32(%rdx), %xmm3
    mulpd %xmm2, %xmm3
    addpd %xmm3, %xmm1

    movupd 48(%rsi), %xmm2
    movupd 48(%rdx), %xmm3
    mulpd %xmm2, %xmm3
    addpd %xmm3, %xmm0

    addq $64, %rsi
    addq $64, %rdx
    decq %rcx
    jnz .L_vector_loop

    # Combine accumulators
    addpd %xmm1, %xmm0

.L_vector_tail:
    # Handle remaining elements 2 at a time (128-bit)
    movq %rdi, %rcx
    andq $7, %rcx   # remainder count (0 to 7)

    # Process 4 elements if possible
    cmpq $4, %rcx
    jl .L_pair_tail

    movupd (%rsi), %xmm2
    movupd (%rdx), %xmm3
    mulpd %xmm2, %xmm3
    addpd %xmm3, %xmm0

    movupd 16(%rsi), %xmm2
    movupd 16(%rdx), %xmm3
    mulpd %xmm2, %xmm3
    addpd %xmm3, %xmm0

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx

.L_pair_tail:
    # Process remaining 2 elements if possible
    cmpq $2, %rcx
    jl .L_single_tail

    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

    movsd 8(%rsi), %xmm2
    movsd 8(%rdx), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rcx

.L_single_tail:
    # Process remaining 1 element if possible
    cmpq $1, %rcx
    jl .L_reduction

    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

.L_reduction:
    # Reduce the 128-bit accumulator
    # xmm0 = [d0, d1]
    subpd %xmm1, %xmm1   # xmm1 = 0
    # Extract the second lane and add it to the first lane
    movhlps %xmm0, %xmm2  # xmm2[0] = xmm0[1]
    addsd %xmm2, %xmm0    # xmm0[0] = xmm0[0] + xmm0[1]

    ret
