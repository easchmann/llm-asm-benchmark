.globl nrm2
.type nrm2, @function

.section .text
nrm2:
    # rdi = n (long)
    # rsi = x (const double*)
    # Return value in xmm0 (double)

    testq %rdi, %rdi
    jle .Lreturn_zero

    # Initialize accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    movq %rdi, %rcx       # Loop counter
    movq %rsi, %rdx       # Pointer to array
    shrq $4, %rcx         # rcx = n / 4 (number of 4-element iterations)
    jz .Ltail             # If n < 4, skip vector loop

    .align 16
.Lvector_loop:
    # Load 4 doubles (256 bits) from memory
    vmovupd (%rdx), %ymm4

    # Square the elements
    vmulpd %ymm4, %ymm4, %ymm4

    # Accumulate into 4 separate registers to break dependency chain
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rdx), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rdx), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rdx), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $128, %rdx       # Advance pointer by 16 doubles (4 * 32 bytes)
    decq %rcx
    jnz .Lvector_loop

    # Horizontal sum of the 4 accumulators (ymm0..ymm3)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # Reduce ymm0 (4 doubles) to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # High 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add low 128 bits

.Ltail:
    # Process remaining elements (n % 16 handled here, but we did n/4 iterations of 4 elements -> 16 elements per loop)
    # Remaining count = n - (original_n/4)*4 = n % 4? No.
    # Loop ran n/4 times. Each iteration processed 4 elements.
    # Total processed = 4 * (n/4) = n - (n%4).
    # Remaining = n % 4.
    movq %rdi, %rcx
    andq $3, %rcx         # rcx = n % 4
    jz .Lsqrt

    .align 4
.Lscalar_loop:
    vmovsd (%rdx), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
