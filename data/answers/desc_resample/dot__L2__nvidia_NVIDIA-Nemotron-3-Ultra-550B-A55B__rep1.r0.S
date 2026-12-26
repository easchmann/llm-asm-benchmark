.section .text
.global dot
.type dot, @function
dot:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0

    vxorpd  %ymm0, %ymm0, %ymm0       # Zero accumulator (AVX2)
    movq    %rdi, %rcx                # Copy n to rcx (loop counter)
    testq   %rcx, %rcx
    jle     .Lreturn_zero             # Guard for n <= 0 (though n >= 1 per spec)

    cmpq    $4, %rcx
    jl      .Lscalar_loop             # If n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1             # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm2             # Load 4 doubles from y (unaligned)

    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0       # Accumulate

    addq    $32, %rsi                 # Advance x pointer (4 * 8 bytes)
    addq    $32, %rdx                 # Advance y pointer
    subq    $4, %rcx                  # Decrement counter by 4
    cmpq    $4, %rcx
    jge     .Lvector_loop

    # Horizontal reduction of ymm0 (4 doubles) -> xmm0 (1 double)
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits to xmm1
    vaddpd       %xmm1, %xmm0, %xmm0  # Add high lane to low lane (xmm0 = [a0+a2, a1+a3])
    vhaddpd      %xmm0, %xmm0, %xmm0  # Horizontal add (xmm0[0] = sum of all 4 elements)

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Ldone

    vmovsd  (%rsi), %xmm1             # Load x[i]
    vmovsd  (%rdx), %xmm2             # Load y[i]
    vmulsd  %xmm2, %xmm1, %xmm1       # xmm1 = x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0       # Accumulate

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
