    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # System V: n -> %rdi, x -> %rsi
    # Returns in %xmm0

    # Scale to avoid overflow/underflow, like BLAS dnrm2
    # First pass: find max absolute value
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    movq %rdi, %rax
    testq %rax, %rax
    jle .Ldone_zero

    # Find max absolute value
    movq %rax, %rcx          # n
    movq %rsi, %rdx          # x
    vbroadcastsd .Lzero(%rip), %ymm2
    vmovupd (%rdx), %ymm3    # first vector (we'll handle remainder later)
    vandpd %ymm2, %ymm3, %ymm3  # clear sign bit for abs value
    # Since n>=1, we can start with copy
    vmovapd %ymm3, %ymm1
    decq %rcx                 # n-1
    jz .Ldone_max1

    # Process 4 elements at a time
    xorl %r8d, %r8d
.Lmax_loop:
    vmovupd 32(%rdx,%r8,8), %ymm3
    vandpd %ymm2, %ymm3, %ymm3
    vmaxpd %ymm1, %ymm3, %ymm1
    addq $4, %r8
    decq %rcx
    jnz .Lmax_loop

.Ldone_max1:
    # Reduce to scalar max in %xmm0
    vperm2f128 $0x88, %ymm1, %ymm1, %ymm4  # lower 128 of ymm1
    vmaxpd %xmm1, %xmm4, %xmm5
    vpermilpd $0x01, %xmm5, %xmm6
    vmaxsd %xmm5, %xmm6, %xmm0

    # Check if max is zero
    vxorpd %xmm7, %xmm7, %xmm7
    vucomisd %xmm0, %xmm7
    je .Lreturn_zero

    # Compute scale = 1/max
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1      # scale = 1/max

    # Second pass: accumulate scaled squares
    vxorpd %ymm4, %ymm4, %ymm4  # sum accumulator
    movq %rdi, %rax
    movq %rsi, %rdx
    movq %rax, %rcx           # n
    # vector broadcast scale
    vbroadcastsd %xmm1, %ymm5

    # Handle first vector
    vmovupd (%rdx), %ymm2
    vmulpd %ymm5, %ymm2, %ymm2  # scale x
    vmulpd %ymm2, %ymm2, %ymm2  # square
    vaddpd %ymm2, %ymm4, %ymm4
    decq %rcx
    jz .Ldone_sum1

    # Loop over remaining 4-element blocks
    xorl %r8d, %r8d
.Lsum_loop:
    vmovupd 32(%rdx,%r8,8), %ymm2
    vmulpd %ymm5, %ymm2, %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    addq $4, %r8
    decq %rcx
    jnz .Lsum_loop

.Ldone_sum1:
    # Reduce sum to scalar
    vperm2f128 $0x88, %ymm4, %ymm4, %ymm2
    vaddpd %xmm4, %xmm2, %xmm3
    vpermilpd $0x01, %xmm3, %xmm2
    vaddsd %xmm3, %xmm2, %xmm0

    # scale back: result = max * sqrt(sum)
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1   # wait wrong, we want result = max * sqrt(sum)
    # Actually we have sum of (x/max)^2, so norm = sqrt(sum) * max
    # Compute sqrt(sum)
    vsqrtsd %xmm0, %xmm0, %xmm0
    # multiply by max (which was in %xmm0 before, but we overwritten)
    # Restore max from earlier stack? Better: compute norm2 = max * sqrt(sum)
    # We still have original max in %xmm0? No overwritten.
    # Let's go back: we had max in %xmm0, then we used it to get scale.
    # We'll recompute max later? Easiest: keep max in memory or register.
    # I'll change approach: compute scale = 1/max, then at end multiply sum by max^2? No.
    # Standard scaler: sum = sum of (x/max)^2, result = max * sqrt(sum)
    # So compute sqrt(sum) then multiply by max. But max might be in %xmm0?
    # Let's use a spare register to store max, e.g., %xmm6 (we used it earlier).
    # We'll restructure below.

    # Better: In the middle we overwrote max, let's store it earlier.
    # I'll rewrite parts.

    # Simpler: Use two-pass but store max in a register like %r12 or in xmm slot.

    # I'll restart implementation with proper register usage.

    # Restart:
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # n->%rdi, x->%rsi
    testq %rdi, %rdi
    jle .Lzero
    # Find max absolute
    vxorpd %ymm0, %ymm0, %ymm0   # zero
    vmovq %rdi, %rax
    movq %rsi, %rdx
    vmovupd (%rdx), %ymm1
    vandpd .Labsmask(%rip), %ymm1, %ymm1  # abs
    vmovapd %ymm1, %ymm2          # max so far
    decq %rax
    jz .Lmax_done
    xorl %r8d, %r8d
.Lmax_loop:
    vmovupd 32(%rdx,%r8,8), %ymm3
    vandpd .Labsmask(%rip), %ymm3, %ymm3
    vmaxpd %ymm2, %ymm3, %ymm2
    addq $4, %r8
    decq %rax
    jnz .Lmax_loop
.Lmax_done:
    # horizontal max of ymm2 -> xmm0
    vperm2f128 $0x88, %ymm2, %ymm2, %ymm3
    vmaxpd %xmm2, %xmm3, %xmm4
    vpermilpd $0x01, %xmm4, %xmm5
    vmaxsd %xmm4, %xmm5, %xmm0

    # if max == 0 return 0
    vxorpd %xmm6, %xmm6, %xmm6
    vucomisd %xmm0, %xmm6
    je .Lzero

    # scale = 1/max, store max in xmm7
    movsd %xmm0, %xmm7
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm6    # scale vector

    # sum squares scaled
    vxorpd %ymm4, %ymm4, %ymm4
    movq %rdi, %rax
    movq %rsi, %rdx
    vmovupd (%rdx), %ymm2
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    decq %rax
    jz .Lsum_done
    xorl %r8d, %r8d
.Lsum_loop:
    vmovupd 32(%rdx,%r8,8), %ymm2
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    addq $4, %r8
    decq %rax
    jnz .Lsum_loop
.Lsum_done:
    # reduce sum to scalar xmm0
    vperm2f128 $0x88, %ymm4, %ymm4, %ymm2
    vaddpd %xmm4, %xmm2, %xmm3
    vpermilpd $0x01, %xmm3, %xmm2
    vaddsd %xmm3, %xmm2, %xmm0

    # result = max * sqrt(sum)
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    ret

.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

    .section .rodata
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .size nrm2, .-nrm2
