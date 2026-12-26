.text
.globl dot
dot:
    // %rdi = long n
    // %rsi = const double *x
    // %rdx = const double *y

    // Use ymm registers (256-bit) for x8 (unrolled) processing.
    // Zero out accumulators (vxorpd with VEX encoding clears upper 128 bits too)
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    // Check if we have at least 8 elements
    cmpq $8, %rdi
    jl .L_vector_tail

    // Set up loop counter for blocks of 8
    movq %rdi, %rcx
    shrq $3, %rcx   // number of 8-element blocks

.L_vector_loop:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    addq $64, %rsi
    addq $64, %rdx
    decq %rcx
    jnz .L_vector_loop

    // Combine accumulators
    vaddpd %ymm1, %ymm0, %ymm0

.L_vector_tail:
    // Handle remaining elements 4 at a time (256-bit)
    // Mask register to determine remaining count
    movq %rdi, %rcx
    andq $7, %rcx   // remainder count (0 to 7)

    // Process 4 elements if possible
    cmpq $4, %rcx
    jl .L_pair_tail

    vmovupd (%rsi), %xmm2
    vmovupd (%rdx), %xmm3
    vmulpd %xmm2, %xmm3, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx

.L_pair_tail:
    // Process remaining 2 elements if possible
    cmpq $2, %rcx
    jl .L_single_tail

    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    vmovsd 8(%rsi), %xmm2
    vmovsd 8(%rdx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rcx

.L_single_tail:
    // Process remaining 1 element if possible
    cmpq $1, %rcx
    jl .L_reduction

    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

.L_reduction:
    // Reduce the 256-bit accumulator (xmm0 has lanes 0,1; implicitly lanes 2,3 are there too but we used partial adds for tail)
    // Actually, we need to properly reduce the full YMM accumulator.
    // We have YMM0 = [d0, d1, d2, d3] and YMM1 = [c0, c1, c2, c3]. 
    // Wait, simplification: we added vectors so YMM0 holds partial sums.
    // Let's just horizontally add YMM0.

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    // xmm0[0] now holds the sum

    vzeroupper
    ret
