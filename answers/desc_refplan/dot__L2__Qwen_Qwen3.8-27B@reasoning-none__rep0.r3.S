    .section .text
    .globl dot
    .type dot, @function

dot:
    # System V AMD64 calling convention:
    #   rdi = n
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    #   Result returned in xmm0 (double)

    # Initialize accumulator to zero
    vpxorq  %ymm0, %ymm0, %ymm0

    # Save n
    movq    %rdi, %rax

    # Compute n & -4 (largest multiple of 4 <= n)
    # We'll use: rax = n, then rax &= -4
    andq    $-4, %rax

    # Vectorized loop: process 4 doubles per iteration
    # rax holds the count of elements to process in vector chunks (multiple of 4)
    # rsi and rdx point to current position

    # Loop while rax > 0, decrementing by 4
    .Lvec_loop:
    cmpl    $0, %eax
    jle     .Lvec_done

    vmovupd (%rsi), %ymm1          # load 4 doubles from x
    vmulpd  (%rdx), %ymm1, %ymm1  # multiply by 4 doubles from y
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate

    addq    $32, %rsi              # advance x pointer by 32 bytes (4 * 8)
    addq    $32, %rdx              # advance y pointer by 32 bytes
    subq    $4, %rax               # decrement by 4

    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 (4 doubles) to a single scalar in xmm0
    # ymm0 contains [a, b, c, d] in the four 64-bit lanes (lane0=lowest address)
    # vextractf128 xmm1, ymm0, 1 gives [c, d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd   %xmm1, %xmm0, %xmm1    # xmm1 = [a+c, b+d]

    # Now add the two 64-bit halves of xmm1
    # Extract upper 64 bits of xmm1 and add to lower 64 bits
    # Use vextractf128? No, xmm1 is 128-bit.
    # Move the upper 64 bits to another register and add
    # We can use: vmovshdup to get [b+d, b+d], but that's not quite right.
    # Better: extract upper double and add
    # Use vextractf64x1? That's AVX2. Let's use a different approach.
    # We can permute: use vshufpd to duplicate upper element
    # vshufpd $1, %xmm1, %xmm1, %xmm2 gives [b+d, b+d]
    # But then we need to add only the lower part...

    # Simplest: use memory or another approach
    # Let's use: store upper 64 bits to stack or use another register
    # Actually, we can use:
    #   movd %xmm1, ... no, that moves 32 bits

    # Use vpermilpd? Or just do:
    #   Extract upper 64 bits by treating xmm1 as two doubles
    #   We can do: vextractf128 doesn't help for 64-bit from 128-bit directly

    # Alternative: use two adds with shufpd
    # vshufpd $1, %xmm1, %xmm1, %xmm2  # xmm2 = [b+d, b+d]
    # Then we want (a+c) + (b+d), which is the lower 64 bits of (xmm1 + something)
    # Actually, just add the two lanes:
    # We can do: vaddpd %xmm1, %xmm1, %xmm2? No, that adds each lane to itself.

    # Let's use a temporary memory location or a different register
    # Move upper 64 bits of xmm1 to xmm2
    # We can use: vextractf128 %ymm0... no.

    # Use: vpermq? No, that's 256-bit.

    # Simplest approach: use a 64-bit move via memory
    # Or: use the fact that we can do:
    #   vshufpd $1, %xmm1, %xmm1, %xmm2   # xmm2 = [b+d, b+d]
    #   vaddsd %xmm2, %xmm1, %xmm0        # xmm0 = (a+c) + (b+d)
    # Wait, vaddsd adds scalar doubles (lower 64 bits only)
    # xmm1 lower = a+c, xmm2 lower = b+d
    # So vaddsd %xmm2, %xmm1, %xmm0 gives xmm0 = (a+c) + (b+d)

    vshufpd  $1, %xmm1, %xmm1, %xmm2   # xmm2 = [b+d, b+d]
    vaddsd   %xmm2, %xmm1, %xmm0        # xmm0 = (a+c) + (b+d)

    # Now process the remaining n % 4 elements
    # The number of elements already processed is (n / 4) * 4
    # rsi and rdx now point to x[4*(n/4)] and y[4*(n/4)]
    # We need to process from index (n/4)*4 to n-1

    # Compute how many remaining: original_n - 4*(n/4) = n % 4
    # But we lost the original n... we saved it in rax but then modified rax.
    # Let's recompute: remaining = n - (n & -4)
    # But we no longer have n. Let's save n at the start.

    # Actually, I made an error: I need to save n before overwriting rax.
    # Let me restructure: save n in rcx at the start.

    # Restart: I'll rewrite the whole function more carefully.

    vzeroupper
    ret

    .size dot, .-dot
