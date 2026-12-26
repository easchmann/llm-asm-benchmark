.text
.globl nrm2
.type nrm2, @function
nrm2:
    # RDI = n (long)
    # RSI = x (const double *)
    # Return: XMM0 = sqrt(sum(x[i]*x[i]))

    # Compute vector loop count (n/4) and remainder (n%4)
    mov     rcx, rdi          # RCX = n
    shr     rcx, 2            # RCX = n / 4 (vector iterations)
    and     rdi, 3            # RDI = n % 4 (remainder)

    # Initialize vector accumulator to zero
    vxorpd  ymm0, ymm0, ymm0  # YMM0 = 0

    # Vector loop: process 4 doubles per iteration
    test    rcx, rcx
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd ymm1, [rsi]       # Load 4 doubles (unaligned)
    vmulpd  ymm1, ymm1, ymm1  # Square each element
    vaddpd  ymm0, ymm0, ymm1  # Accumulate
    add     rsi, 32           # Advance pointer by 32 bytes (4*8)
    dec     rcx
    jnz     .Lvector_loop

    # Reduce YMM0 (4 doubles) to scalar in XMM0
    vextractf128 xmm1, ymm0, 1   # Extract high 128 bits to XMM1
    vaddpd  xmm0, xmm0, xmm1     # Add low and high halves (2 doubles)
    vmovhlps xmm1, xmm0          # Move high 64 bits of XMM0 to low of XMM1
    vaddsd  xmm0, xmm0, xmm1     # Final scalar sum in XMM0

    # Scalar remainder loop: process 1-3 elements
.Lscalar_loop:
    test    rdi, rdi
    jz      .Ldone

.Lscalar_iter:
    movsd   xmm1, [rsi]       # Load double
    mulsd   xmm1, xmm1        # Square
    addsd   xmm0, xmm0, xmm1  # Accumulate
    add     rsi, 8            # Advance pointer by 8 bytes
    dec     rdi
    jnz     .Lscalar_iter

.Ldone:
    vsqrtsd xmm0, xmm0, xmm0  # Square root
    vzeroupper                # Avoid AVX-SSE transition penalty
    ret

.size nrm2, .-nrm2
