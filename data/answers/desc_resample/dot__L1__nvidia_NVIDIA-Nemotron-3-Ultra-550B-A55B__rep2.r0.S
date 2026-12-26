.globl dot
.type dot, @function
dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # Return: xmm0 = double

    movq    %rdi, %r8            # Save n in r8
    vxorpd  %ymm0, %ymm0, %ymm0  # Zero accumulator (ymm0)

    shrq    $2, %rdi             # rdi = n / 4 (vector iteration count)
    jz      .Lscalar_entry       # If n < 4, skip vector loop

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1        # Load 4 doubles from x
    vmovupd (%rdx), %ymm2        # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1  # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0  # Accumulate
    addq    $32, %rsi            # Advance x pointer (4 * 8)
    addq    $32, %rdx            # Advance y pointer
    decq    %rdi
    jnz     .Lvector_loop

    # Horizontal reduction of ymm0 (4 doubles) to xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits (2 doubles)
    vaddpd  %xmm1, %xmm0, %xmm0     # Add high to low (xmm0 = [d1+d3, d0+d2])
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add -> xmm0[63:0] = sum of all 4

.Lscalar_entry:
    # Handle remainder (n % 4)
    andq    $3, %r8             # r8 = n % 4
    jz      .Ldone              # No remainder

    movq    %r8, %rcx           # Remainder count in rcx
    .p2align 4
.Lscalar_loop:
    movsd   (%rsi), %xmm1       # Load x[i]
    mulsd   (%rdx), %xmm1       # Multiply by y[i]
    addsd   %xmm1, %xmm0        # Accumulate in low 64 bits of xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size dot, .-dot
