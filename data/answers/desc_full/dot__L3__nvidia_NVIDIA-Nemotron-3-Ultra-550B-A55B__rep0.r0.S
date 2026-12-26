.section .text
.globl dot
.type dot, @function
dot:
    # double dot(long n, const double *x, const double *y)
    # RDI = n, RSI = x, RDX = y
    # Return value in XMM0

    vxorpd   %xmm0, %xmm0, %xmm0       # Zero accumulator (scalar + vector high bits)
    cmp      $8, %rdi
    jl       .L_scalar_loop            # If n < 8, skip vector loop

    # Vector loop: process 8 doubles (2 YMM registers) per iteration
    mov      %rdi, %rcx
    shr      $3, %rcx                  # RCX = n / 8
    vxorpd   %ymm1, %ymm1, %ymm1       # Second accumulator

.L_vec_loop:
    vmovupd  (%rsi), %ymm2             # Load x[i..i+3]
    vmovupd  (%rdx), %ymm3             # Load y[i..i+3]
    vmulpd   %ymm3, %ymm2, %ymm2       # Multiply
    vaddpd   %ymm2, %ymm0, %ymm0       # Accumulate in ymm0

    vmovupd  32(%rsi), %ymm4           # Load x[i+4..i+7]
    vmovupd  32(%rdx), %ymm5           # Load y[i+4..i+7]
    vmulpd   %ymm5, %ymm4, %ymm4       # Multiply
    vaddpd   %ymm4, %ymm1, %ymm1       # Accumulate in ymm1

    add      $64, %rsi                 # Advance pointers by 8 doubles (64 bytes)
    add      $64, %rdx
    dec      %rcx
    jnz      .L_vec_loop

    # Combine the two vector accumulators
    vaddpd   %ymm1, %ymm0, %ymm0

    # Horizontal reduction of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1      # Extract high 128 bits
    vaddpd   %xmm1, %xmm0, %xmm0       # Add high to low
    haddpd   %xmm0, %xmm0              # Add adjacent pairs
    haddpd   %xmm0, %xmm0              # Sum final two elements -> low qword of xmm0

    # Handle remainder elements (n % 8)
    and      $7, %rdi
    test     %rdi, %rdi
    jz       .L_return

.L_scalar_loop:
    vmovsd   (%rsi), %xmm1             # Load x[i]
    vmovsd   (%rdx), %xmm2             # Load y[i]
    vmulsd   %xmm2, %xmm1, %xmm1       # Multiply
    vaddsd   %xmm1, %xmm0, %xmm0       # Accumulate
    add      $8, %rsi
    add      $8, %rdx
    dec      %rdi
    jnz      .L_scalar_loop

.L_return:
    ret
