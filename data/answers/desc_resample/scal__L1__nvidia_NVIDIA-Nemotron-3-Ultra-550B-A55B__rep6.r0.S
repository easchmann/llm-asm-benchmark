.section .text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # RDI = n (number of elements)
    # XMM0 = a (scalar multiplier)
    # RSI = x (pointer to array)

    # Broadcast scalar 'a' to all 4 lanes of YMM0 (AVX2)
    vbroadcastsd    %xmm0, %ymm0

    # Check if n < 4 to skip vector loop
    cmpq    $3, %rdi
    jbe     .L_scalar_cleanup

    # Main vector loop: process 4 elements per iteration (YMM = 4 doubles)
    movq    %rdi, %rcx        # Copy n to RCX for loop counter
    shrq    $2, %rcx          # RCX = n / 4
    testq   %rcx, %rcx
    jz      .L_scalar_cleanup

.L_vector_loop:
    # Load 4 doubles (unaligned)
    vmovupd (%rsi), %ymm1
    # Multiply by broadcasted scalar
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles (unaligned)
    vmovupd %ymm1, (%rsi)
    # Advance pointer by 32 bytes (4 * 8)
    addq    $32, %rsi
    # Decrement counter and loop
    decq    %rcx
    jnz     .L_vector_loop

    # Handle remainder elements (n % 4)
    andq    $3, %rdi
    jz      .L_done

.L_scalar_cleanup:
    # Process remaining 1, 2, or 3 elements using scalar XMM ops
    # XMM0 contains 'a' in both low and high 64 bits (from vbroadcastsd)
    testq   %rdi, %rdi
    jz      .L_done

    cmpq    $2, %rdi
    jae     .L_two_or_three

    # Case: 1 element remaining
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    jmp     .L_done

.L_two_or_three:
    # Case: 2 or 3 elements remaining -> process 2 first
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdi
    jz      .L_done

    # Case: 3rd element remaining
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)

.L_done:
    # Clean up upper YMM state for ABI compliance / callee expectations
    vzeroupper
    ret

.size scal, .-scal
