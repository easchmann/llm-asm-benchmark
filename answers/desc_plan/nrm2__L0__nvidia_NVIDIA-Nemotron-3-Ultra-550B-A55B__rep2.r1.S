.text
.globl nrm2
.type nrm2, @function
nrm2:
    # %rdi = n (long)
    # %rsi = x (const double *)
    # Return: %xmm0 = sqrt(sum(x[i]*x[i]))

    # Compute vector loop count (n/4) and remainder (n%4)
    movq    %rdi, %rcx          # %rcx = n
    shrq    $2, %rcx            # %rcx = n / 4 (vector iterations)
    andq    $3, %rdi            # %rdi = n % 4 (remainder)

    # Initialize vector accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0  # %ymm0 = 0

    # Vector loop: process 4 doubles per iteration
    testq   %rcx, %rcx
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1  # Square each element
    vaddpd  %ymm1, %ymm0, %ymm0  # Accumulate
    addq    $32, %rsi           # Advance pointer by 32 bytes (4*8)
    decq    %rcx
    jnz     .Lvector_loop

    # Reduce %ymm0 (4 doubles) to scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits to %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # Add low and high halves (2 doubles)
    vmovhlps %xmm0, %xmm1           # Move high 64 bits of %xmm0 to low of %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # Final scalar sum in %xmm0

    # Scalar remainder loop: process 1-3 elements
.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_iter:
    movsd   (%rsi), %xmm1       # Load double
    mulsd   %xmm1, %xmm1        # Square
    addsd   %xmm1, %xmm0        # Accumulate
    addq    $8, %rsi            # Advance pointer by 8 bytes
    decq    %rdi
    jnz     .Lscalar_iter

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0  # Square root
    vzeroupper                   # Avoid AVX-SSE transition penalty
    ret

.size nrm2, .-nrm2
