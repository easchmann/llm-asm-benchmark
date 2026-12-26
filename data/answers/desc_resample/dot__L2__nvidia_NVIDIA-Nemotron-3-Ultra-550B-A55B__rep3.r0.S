.section .text
.globl dot
.type dot, @function
dot:
    # double dot(long n, const double *x, const double *y)
    # RDI = n, RSI = x, RDX = y
    # Return value in XMM0

    vxorpd   %ymm0, %ymm0, %ymm0        # Zero accumulator (YMM0 / XMM0)
    cmp      $4, %rdi
    jl       .L_scalar                  # If n < 4, skip vector loop

    .p2align 4
.L_vector_loop:
    vmovupd  (%rsi), %ymm1              # Load 4 doubles from x
    vmovupd  (%rdx), %ymm2              # Load 4 doubles from y
    vmulpd   %ymm2, %ymm1, %ymm1        # ymm1 = x * y
    vaddpd   %ymm1, %ymm0, %ymm0        # Accumulate
    add      $32, %rsi                  # Advance x pointer (4 * 8)
    add      $32, %rdx                  # Advance y pointer
    sub      $4, %rdi                   # Decrement count
    cmp      $4, %rdi
    jge      .L_vector_loop

    # Horizontal reduction of YMM0 -> XMM0
    vextractf128 $1, %ymm0, %xmm1       # Extract high 128 bits
    vaddpd   %xmm1, %xmm0, %xmm0        # Add high to low
    vhaddpd  %xmm0, %xmm0, %xmm0        # Horizontal add within 128 bits -> result in low 64 bits

    test     %rdi, %rdi
    jz       .L_return                  # No remainder

.L_scalar:
    # Process remaining 1-3 elements (or all if n < 4)
    # XMM0 holds current sum (low 64 bits)
    .p2align 4
.L_scalar_loop:
    movsd    (%rsi), %xmm1              # Load x[i]
    mulsd    (%rdx), %xmm1              # Multiply by y[i]
    addsd    %xmm1, %xmm0               # Accumulate
    add      $8, %rsi
    add      $8, %rdx
    dec      %rdi
    jnz      .L_scalar_loop

.L_return:
    ret

.size dot, .-dot
