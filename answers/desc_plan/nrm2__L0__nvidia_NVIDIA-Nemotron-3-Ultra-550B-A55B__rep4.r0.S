.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    /* RDI = n (long), RSI = x (const double *) */
    /* Save original n for remainder calculation */
    movq    %rdi, %r8              # R8 = n

    /* Vector loop counter = n / 4 */
    shrq    $2, %rdi               # RDI = n >> 2
    movq    %rdi, %rcx             # RCX = number of 4-element chunks

    /* Initialize vector accumulator to zero */
    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    testq   %rcx, %rcx
    je      .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1          # Load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1    # Square each element
    vaddpd  %ymm1, %ymm0, %ymm0    # Accumulate
    addq    $32, %rsi              # Advance pointer by 32 bytes
    decq    %rcx
    jne     .Lvector_loop

    /* Horizontal reduction of YMM0 to scalar in XMM0 */
.Lremainder:
    vextractf128 $1, %ymm0, %xmm1  # High 128 bits -> XMM1
    vaddpd  %xmm1, %xmm0, %xmm0    # Add high to low (two partial sums)
    vshufpd $1, %xmm0, %xmm0, %xmm1 # Swap the two doubles
    vaddpd  %xmm1, %xmm0, %xmm0    # Add swapped -> both lanes hold total sum

    /* Compute remainder count: n % 4 */
    andq    $3, %r8                # R8 = n & 3
    movq    %r8, %rcx              # RCX = remainder counter
    testq   %rcx, %rcx
    je      .Lsqrt

    /* Scalar remainder loop: process 1 double per iteration */
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1          # Load one double
    vmulsd  %xmm1, %xmm1, %xmm1    # Square
    vaddsd  %xmm1, %xmm0, %xmm0    # Add to scalar accumulator (low double of XMM0)
    addq    $8, %rsi               # Advance pointer by 8 bytes
    decq    %rcx
    jne     .Lscalar_loop

    /* Square root of the accumulated sum */
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt(low double) -> XMM0

    ret
.size nrm2, .-nrm2
