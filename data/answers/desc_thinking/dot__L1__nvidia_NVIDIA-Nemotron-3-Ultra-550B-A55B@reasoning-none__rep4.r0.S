# double dot(long n, const double *x, const double *y)
# Computes the dot product of vectors x and y of length n using AVX2/FMA.
# System V AMD64 ABI: n in %rdi, x in %rsi, y in %rdx. Return in %xmm0.

.section .text
.global dot
.type dot, @function
dot:
    # Function prologue (no stack frame needed for locals if we use registers,
    # but we must save callee-saved registers we modify: %rbx, %rbp, %r12-%r15).
    # We will use %rbx for the loop counter / address increment.

    testq   %rdi, %rdi          # Check if n <= 0 (though problem states n >= 1)
    jle     .L_return_zero

    vxorpd  %ymm0, %ymm0, %ymm0 # Accumulator 0 (sum0)
    vxorpd  %ymm1, %ymm1, %ymm1 # Accumulator 1 (sum1)
    vxorpd  %ymm2, %ymm2, %ymm2 # Accumulator 2 (sum2)
    vxorpd  %ymm3, %ymm3, %ymm3 # Accumulator 3 (sum3)

    movq    %rdi, %rbx          # rbx = n
    xorq    %rax, %rax          # rax = index offset (bytes) = 0
    shrq    $4, %rbx            # rbx = n / 4 (number of 4-element chunks)
    jz      .L_tail_loop_entry  # If n < 4, skip vector loop

    # Align loop entry for performance
    .p2align 4
.L_vector_loop:
    # Load 4 doubles (256 bits) from x and y
    # Using VMOVUPD (unaligned) as alignment is not guaranteed.
    # Addressing: base + index (rax = byte offset)
    vmovupd (%rsi,%rax), %ymm4      # Load x[i..i+3]
    vmovupd (%rdx,%rax), %ymm5      # Load y[i..i+3]

    # Fused Multiply-Add: sum += x * y
    vfmadd231pd %ymm4, %ymm5, %ymm0 # sum0 += x0 * y0

    vmovupd 32(%rsi,%rax), %ymm4    # Load x[i+4..i+7]
    vmovupd 32(%rdx,%rax), %ymm5    # Load y[i+4..i+7]
    vfmadd231pd %ymm4, %ymm5, %ymm1 # sum1 += x1 * y1

    vmovupd 64(%rsi,%rax), %ymm4    # Load x[i+8..i+11]
    vmovupd 64(%rdx,%rax), %ymm5    # Load y[i+8..i+11]
    vfmadd231pd %ymm4, %ymm5, %ymm2 # sum2 += x2 * y2

    vmovupd 96(%rsi,%rax), %ymm4    # Load x[i+12..i+15]
    vmovupd 96(%rdx,%rax), %ymm5    # Load y[i+12..i+15]
    vfmadd231pd %ymm4, %ymm5, %ymm3 # sum3 += x3 * y3

    addq    $128, %rax            # Advance byte offset by 16 doubles * 8 bytes = 128
    decq    %rbx                  # Decrement chunk counter
    jnz     .L_vector_loop

.L_tail_loop_entry:
    # Horizontal sum of the 4 YMM accumulators
    # sum0 += sum1, sum2 += sum3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0   # ymm0 holds partial sums (4 lanes)

    # Reduce ymm0 (4 doubles) to a single scalar in xmm0
    # Extract high 128 bits (lanes 2,3) to xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add low 128 (lanes 0,1) and high 128 (lanes 2,3) -> xmm0 has 2 partial sums
    vaddpd  %xmm1, %xmm0, %xmm0
    # Swap the two doubles in xmm0 and add -> scalar result in low 64 bits of xmm0
    vpermute_pd $1, %xmm0, %xmm1  # Swap lanes
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle remainder elements (n % 16)
    # Original n is in %rdi. Processed count = (original_n / 16) * 16.
    # We can compute remainder index: (n & -16) * 8 bytes offset.
    # But easier: use original n in rdi, compute remainder count.
    movq    %rdi, %rcx
    andq    $15, %rcx             # rcx = n % 16
    jz      .L_done               # No remainder

    # Remainder loop: scalar cleanup
    # rax currently holds byte offset of processed elements (multiple of 128)
    .p2align 2
.L_scalar_loop:
    vmovsd  (%rsi,%rax), %xmm1    # Load x[i]
    vmovsd  (%rdx,%rax), %xmm2    # Load y[i]
    vmulsd  %xmm2, %xmm1, %xmm1   # x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0   # Accumulate
    addq    $8, %rax              # Next element
    decq    %rcx
    jnz     .L_scalar_loop

.L_done:
    vzeroupper                    # Clear upper YMM state for ABI compatibility (legacy SSE callers)
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
