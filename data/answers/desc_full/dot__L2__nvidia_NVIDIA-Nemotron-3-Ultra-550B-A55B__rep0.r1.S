.section .text
.globl dot
.type dot, @function
dot:
    # System V AMD64 ABI calling convention:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0

    movq    %rdi, %rcx                # Copy n to rcx for loop counter
    vxorpd  %ymm0, %ymm0, %ymm0       # Zero vector accumulator (ymm0)
    vxorpd  %xmm1, %xmm1, %xmm1       # Zero scalar accumulator (xmm1)

    cmpq    $4, %rcx
    jl      .L_scalar_loop            # If n < 4, skip vectorized loop

    .p2align 4                        # Align loop entry for performance
.L_vector_loop:
    vmovupd (%rsi), %ymm2             # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm3             # Load 4 doubles from y (unaligned)
    vmulpd  %ymm3, %ymm2, %ymm2       # ymm2 = x * y (element-wise)
    vaddpd  %ymm2, %ymm0, %ymm0       # Accumulate into ymm0

    addq    $32, %rsi                 # Advance x pointer by 4 * 8 bytes
    addq    $32, %rdx                 # Advance y pointer by 4 * 8 bytes
    subq    $4, %rcx                  # Decrement counter by 4
    cmpq    $4, %rcx
    jge     .L_vector_loop            # Continue while counter >= 4

.L_scalar_loop:
    testq   %rcx, %rcx
    je      .L_reduce                 # No remainder elements

    vmovsd  (%rsi), %xmm2             # Load scalar double from x
    vmulsd  (%rdx), %xmm2, %xmm2      # Multiply by y element
    vaddsd  %xmm2, %xmm1, %xmm1       # Accumulate into scalar accumulator (xmm1)

    addq    $8, %rsi                  # Advance pointers by 8 bytes
    addq    $8, %rdx
    decq    %rcx
    jne     .L_scalar_loop

.L_reduce:
    # Horizontal reduction of ymm0 (4 partial sums) to xmm0 (scalar)
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm2     # xmm2 = [s2, s3] (high 128 bits)
    vaddpd  %xmm2, %xmm0, %xmm0       # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [s0+s1+s2+s3, s0+s1+s2+s3]

    # Add scalar remainder sum (in xmm1) to the vector sum (in xmm0)
    vaddsd  %xmm1, %xmm0, %xmm0       # Result in low 64 bits of xmm0

    ret

.size dot, .-dot
