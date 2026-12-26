.section .text
.balign 32
.globl dot
.type dot, @function

dot:
    # RDI = n (long)
    # RSI = x (const double *)
    # RDX = y (const double *)
    # Return: XMM0 = sum

    # Handle small n (< 16) with scalar loop
    cmp     $16, %rdi
    jl      .L_scalar_small

    # Zero 4 YMM accumulators for 16-element unrolling (4 per YMM)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Calculate main loop count (n / 16)
    mov     %rdi, %rax
    shr     $4, %rax              # rax = n / 16
    test    %rax, %rax
    jz      .L_remainder_setup

    # Main vector loop: process 16 doubles (4 YMM registers) per iteration
    .balign 32
.L_vec_loop:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vfmadd231pd (%rdx), %ymm4, %ymm0
    vfmadd231pd 32(%rdx), %ymm5, %ymm1
    vfmadd231pd 64(%rdx), %ymm6, %ymm2
    vfmadd231pd 96(%rdx), %ymm7, %ymm3

    add     $128, %rsi            # 16 * 8 bytes
    add     $128, %rdx
    dec     %rax
    jnz     .L_vec_loop

    # Combine the 4 accumulators into YMM0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

.L_remainder_setup:
    # Remainder elements (n % 16)
    and     $15, %rdi
    jz      .L_hadd_final         # No remainder, horizontal sum and return

    # Reduce YMM0 (4 partial sums) to scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1     # High 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0  # Add high to low (2 doubles)
    vhaddpd      %xmm0, %xmm0, %xmm0  # Horizontal add -> result in low 64 bits of XMM0

    # Scalar remainder loop
.L_scalar_remainder:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_scalar_remainder

    ret

# Scalar fallback for n < 16
.L_scalar_small:
    vxorpd  %xmm0, %xmm0, %xmm0
    test    %rdi, %rdi
    jz      .L_return_zero
.L_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_scalar_loop
.L_return_zero:
    ret

# Horizontal reduction of YMM0 (4 doubles) -> XMM0 (1 double)
.L_hadd_final:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
