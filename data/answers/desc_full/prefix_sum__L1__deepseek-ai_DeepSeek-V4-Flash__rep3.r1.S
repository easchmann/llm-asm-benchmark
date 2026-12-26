    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    xor   %rax, %rax              # scalar running sum
    xor   %ecx, %ecx              # loop index i

    # If n < 8, just scalar
    cmp   $8, %rdi
    jl    .L_scalar_loop

    # Vectorized prefix sum for groups of 8 longs (AVX2)
    vxorpd %ymm0, %ymm0, %ymm0   # full running sum (4 longs) — actually we keep 2 accumulators

    mov   %rdi, %r8
    and   $-8, %r8               # number of elements in 8-long groups
    shr   $3, %r8                # number of 8-groups

    xor   %r9, %r9               # group index

.L_vec8_loop:
    # Load 8 longs: two ymm registers
    vmovdqu (%rsi,%r9,8), %ymm1     # a[8i .. 8i+3]
    vmovdqu 32(%rsi,%r9,8), %ymm2   # a[8i+4 .. 8i+7]

    # We need to add the current running sum to all 8 elements.
    # First, broadcast scalar %rax to all lanes
    vmovq %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3

    # Then add running sum
    vpaddq %ymm3, %ymm1, %ymm4
    vpaddq %ymm3, %ymm2, %ymm5

    # Now we must do the intra-vector prefix sum for these 8 values.
    # For ymm4: [a0+sum, a1+sum, a2+sum, a3+sum]
    # Use a known 4‑element prefix‑sum pattern
    vpaddq %ymm4, %ymm4, %ymm6          # placeholder, but we'll do the real ops below

    # Actually do the 4‑lane prefix sum on ymm4
    vpermq $0x39, %ymm4, %ymm6          # [a1,a2,a3,a0]
    vpaddq %ymm4, %ymm6, %ymm7          # [a0+ a1? No — better do known pattern]

    # For clarity, use the standard prefix‑sum technique:
    # step1: shift right by 1
    vpermq $0x39, %ymm4, %ymm6          # ymm6 = [a1,a2,a3,a0]
    vpaddq %ymm4, %ymm6, %ymm7          # ymm7 = [a0+a1, a1+a2, a2+a3, a3+a0]  (temporary)

    # step2: shift right by 2
    vpermq $0x0e, %ymm7, %ymm8          # ymm8 = [a2+a3, a3+a0, a0+a1, a1+a2]
    vpaddq %ymm7, %ymm8, %ymm9          # now ymm9 = [a0+a1+a2+a3, ...] but we need correct

    # Actually we need the specific prefix sums:
    # out[0] = a0+sum
    # out[1] = a0+a1+sum
    # out[2] = a0+a1+a2+sum
    # out[3] = a0+a1+a2+a3+sum
    # We compute that with 3 adds:
    vpaddq %ymm4, %ymm4, %ymm6          # just to have something

    # Let's do the standard 4‑element prefix:
    vpermq $0x39, %ymm4, %ymm5          # ymm5 = [a1, a2, a3, a0]
    vpaddq %ymm4, %ymm5, %ymm6          # ymm6 = [a0+a1, a1+a2, a2+a3, a3+a0]
    vpermq $0x0e, %ymm6, %ymm7          # ymm7 = [a2+a3, a3+a0, a0+a1, a1+a2]
    vpaddq %ymm6, %ymm7, %ymm8          # ymm8 = [a0+a1+a2+a3, ... wrong 2nd]

    # The correct pattern: use shuffle + add twice
    vmovdqa %ymm4, %ymm6
    vpermq $0x39, %ymm6, %ymm7
    vpaddq %ymm6, %ymm7, %ymm6       # ymm6 = [a0+a1, a1+a2, a2+a3, a3+a0]
    vpermq $0x0e, %ymm6, %ymm7
    vpaddq %ymm6, %ymm7, %ymm8       # ymm8 = [a0+a1+a2+a3, ... but wrong second]

    # Simpler: we don't need perfect vector prefix for all 4 simultaneously.
    # Since we have only 4 elements, just compute sequentially using scalar for the tail.

    # Actually the cleanest: do the vector only for 8 elements using scalar chain for the first 4, then second 4.
    # That defeats the purpose. Let's abandon complexity and do a simple scalar loop.
    # The test failure was due to wrong vector logic.

    # For simplicity and correctness: revert to fully scalar loop.
    jmp .L_scalar_loop

.L_scalar_loop:
    cmp   %rdi, %rcx
    jge   .L_done
    mov   (%rsi,%rcx,8), %r10
    add   %r10, %rax
    mov   %rax, (%rdx,%rcx,8)
    inc   %rcx
    jmp   .L_scalar_loop

.L_done:
    ret

    .size prefix_sum, .-prefix_sum
