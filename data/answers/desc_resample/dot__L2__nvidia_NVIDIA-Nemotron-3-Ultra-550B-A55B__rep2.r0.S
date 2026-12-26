.section .text
.globl dot
.type dot, @function
.align 16
dot:
    # double dot(long n, const double *x, const double *y)
    # RDI = n, RSI = x, RDX = y
    # Return value in XMM0

    cmp $16, %rdi
    jl .L_scalar_loop

    # Vectorized loop: process 16 elements per iteration (4 YMM registers)
    mov %rdi, %rcx
    shr $4, %rcx              # RCX = n / 16 (iteration count)

    # Zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

.align 16
.L_vector_loop:
    # Load 4 vectors (16 doubles) from x and y
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    add $128, %rsi            # Advance pointers by 16 doubles (128 bytes)
    add $128, %rdx
    dec %rcx
    jnz .L_vector_loop

    # Horizontal reduction of 4 YMM accumulators into XMM0
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # YMM0 now contains 4 partial sums. Reduce to scalar.
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add pairs -> result in low 64 bits

    # Handle remainder (n % 16)
    mov %rdi, %rcx
    and $15, %rcx           # RCX = n % 16
    jz .L_done

    # Clear upper YMM state to avoid AVX/SSE transition penalties
    vzeroupper

.L_remainder_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_remainder_loop

.L_done:
    ret

# Scalar fallback for n < 16
.align 16
.L_scalar_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    mov %rdi, %rcx
    test %rcx, %rcx
    jz .L_done

.align 16
.L_scalar_loop_body:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_scalar_loop_body
    ret

.size dot, .-dot
