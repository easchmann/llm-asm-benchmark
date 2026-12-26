    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # rdx = y (pointer to double array)
    #
    # Return value in xmm0 (double)

    # Check if n <= 0 (shouldn't happen per spec, but safe)
    test    %rdi, %rdi
    jle     .L_return_zero

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Check if we can use AVX2 (process 4 doubles at a time)
    cmp     $4, %rdi
    jl      .L_scalar_loop

.L_avx2_loop:
    # Process 4 doubles at a time using AVX2
    # We need at least 4 elements remaining
    cmp     $4, %rdi
    jl      .L_avx2_cleanup

    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1       # Load x[i..i+3]
    vmovupd (%rdx), %ymm2       # Load y[i..i+3]

    # Multiply and add
    vmulpd  %ymm1, %ymm2, %ymm1 # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate

    # Move to next 4 elements
    add     $32, %rsi            # 4 * 8 bytes
    add     $32, %rdx
    sub     $4, %rdi

    jmp     .L_avx2_loop

.L_avx2_cleanup:
    # Sum the 4 accumulators in ymm0 into a single value
    # ymm0 has 4 doubles: [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits [c, d]
    addpd   %xmm1, %xmm0            # xmm0 = [a+c, b+d]
    unpckhpd %xmm0, %xmm1           # xmm1 = [b+d, ?]
    addsd   %xmm1, %xmm0            # xmm0[0] = a+c + b+d

    # Now process remaining elements with scalar loop
    test    %rdi, %rdi
    jz      .L_return

.L_scalar_loop:
    movsd   (%rsi), %xmm1        # Load x[i]
    mulsd   (%rdx), %xmm1        # Multiply by y[i]
    addsd   %xmm1, %xmm0         # Add to accumulator

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_scalar_loop

.L_return:
    vzeroupper                   # Clear upper bits of YMM registers
    ret

.L_return_zero:
    xorpd   %xmm0, %xmm0
    ret
