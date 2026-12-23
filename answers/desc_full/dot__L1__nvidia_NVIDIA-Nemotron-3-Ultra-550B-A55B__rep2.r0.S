.section .text
.globl dot
.type dot, @function
dot:
    # System V AMD64 ABI:
    # RDI = n (long)
    # RSI = x (const double *)
    # RDX = y (const double *)
    # Return value in XMM0

    movq    %rdi, %rcx            # Copy n to RCX for loop counter
    vxorpd  %xmm0, %xmm0, %xmm0   # Zero scalar accumulator (return register)
    vxorpd  %ymm0, %ymm0, %ymm0   # Zero vector accumulators (4x YMM)
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $16, %rcx
    jl      .L_scalar_cleanup     # If n < 16, skip vectorized loop

    # Main vectorized loop: processes 16 doubles (4 YMM registers) per iteration
    .p2align 4
.L_vector_loop:
    # Load 4 YMM vectors from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Fused Multiply-Add: acc += x * y
    vfmadd231pd (%rdx), %ymm4, %ymm0
    vfmadd231pd 32(%rdx), %ymm5, %ymm1
    vfmadd231pd 64(%rdx), %ymm6, %ymm2
    vfmadd231pd 96(%rdx), %ymm7, %ymm3

    addq    $128, %rsi            # Advance x pointer by 16 * 8 bytes
    addq    $128, %rdx            # Advance y pointer by 16 * 8 bytes
    subq    $16, %rcx             # Decrement counter by 16
    cmpq    $16, %rcx
    jge     .L_vector_loop

    # Horizontal sum of the 4 YMM accumulators into YMM0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Reduce YMM0 (4 doubles) to XMM0 (1 double)
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits to XMM1
    vaddpd  %xmm1, %xmm0, %xmm0     # Add high and low 128 bits
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add: xmm0[0] += xmm0[1]
    # Result is in low 64 bits of XMM0

.L_scalar_cleanup:
    # Handle remaining 0-15 elements using scalar instructions
    testq   %rcx, %rcx
    jz      .L_done

.L_scalar_loop:
    vmovsd  (%rsi), %xmm1           # Load x[i]
    vmulsd  (%rdx), %xmm1, %xmm1    # Multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # Accumulate
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar_loop

.L_done:
    ret

.size dot, .-dot
