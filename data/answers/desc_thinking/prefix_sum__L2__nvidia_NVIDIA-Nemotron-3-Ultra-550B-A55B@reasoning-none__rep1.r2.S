.section .text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # rdi = n (length)
    # rsi = a (input pointer)
    # rdx = out (output pointer)

    test %rdi, %rdi
    jz .Ldone

    xor %rax, %rax          # i = 0
    xor %r8, %r8            # running sum (scalar)

    cmp $4, %rdi
    jl .Lscalar_loop

    # Vectorized main loop: process 4 elements per iteration (AVX2, 256-bit)
    vpxor %ymm0, %ymm0, %ymm0    # ymm0 = vector running sum (broadcasted)

.Lvec_loop:
    # Load 4 elements from a
    vmovdqu (%rsi, %rax, 8), %ymm2

    # Compute inclusive scan within the vector (ymm2)
    # Step 1: add adjacent pairs (offset 1)
    vpslldq $8, %ymm2, %ymm3
    vpaddq %ymm2, %ymm3, %ymm3
    # Step 2: add offset 2
    vpslldq $16, %ymm3, %ymm4
    vpaddq %ymm3, %ymm4, %ymm4
    # Now ymm4 contains inclusive scan of the loaded vector relative to its own start

    # Add running sum (ymm0) to all lanes
    vpaddq %ymm0, %ymm4, %ymm4

    # Store to out
    vmovdqu %ymm4, (%rdx, %rax, 8)

    # Extract last element of ymm4 (lane 3) to update running sum
    vmovq %xmm4, %r8        # low 64 bits of xmm4 (lane 0)
    vpextrq $1, %xmm4, %r8  # extract lane 1 (64-bit) -> this is the 2nd qword (index 1? wait)
    # Correction: ymm4 has 4 lanes. Indices 0,1,2,3.
    # xmm4 is low 128 bits: lanes 0,1.
    # vpextrq $1, %xmm4, %r8 extracts lane 1 of xmm4 (which is lane 1 of ymm4).
    # We need lane 3 (index 3).
    # Lane 3 is in high 128 bits. Use vextracti128 to get high 128 to xmm, then vpextrq $1.
    vextracti128 $1, %ymm4, %xmm5
    vpextrq $1, %xmm5, %r8  # extract 2nd qword of high 128 (lane 3 of ymm)

    # Broadcast new running sum to ymm0 for next iteration
    vpbroadcastq %r8, %ymm0

    add $4, %rax
    cmp %rdi, %rax
    jl .Lvec_loop

    # Clean up upper ymm state (good practice for AVX/SSE transition)
    vzeroupper

    # Process remaining elements (0-3) with scalar loop
    cmp %rdi, %rax
    jge .Ldone

.Lscalar_loop:
    mov (%rsi, %rax, 8), %r9
    add %r9, %r8
    mov %r8, (%rdx, %rax, 8)
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
