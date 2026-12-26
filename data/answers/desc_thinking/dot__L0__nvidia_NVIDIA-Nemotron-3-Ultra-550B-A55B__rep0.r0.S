.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Return:
    #   xmm0 = result (double)

    # Zero 4 YMM accumulators (256-bit = 4 doubles each)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Calculate vector loop count (n / 16)
    mov     %rdi, %rcx
    shr     $4, %rcx              # rcx = n / 16
    jz      .Lremainder           # Skip vector loop if n < 16

    # Align pointers to 32-byte boundary for potentially better performance
    # (vmovupd handles unaligned, but aligned is faster on some uarchs)
    # Not strictly required for correctness.

.Lvector_loop:
    # Load 16 doubles (4 YMM registers) from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Load 16 doubles from y
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # Multiply x * y
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    # Advance pointers (16 * 8 = 128 bytes)
    add     $128, %rsi
    add     $128, %rdx

    dec     %rcx
    jnz     .Lvector_loop

    # Horizontal sum of the 4 YMM accumulators into XMM0
    # Extract high 128 bits (lanes 2-3) of each YMM and add to low 128 bits (lanes 0-1)
    vextractf128 $1, %ymm0, %xmm4
    vextractf128 $1, %ymm1, %xmm5
    vextractf128 $1, %ymm2, %xmm6
    vextractf128 $1, %ymm3, %xmm7

    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm1, %xmm1
    vaddpd  %xmm6, %xmm2, %xmm2
    vaddpd  %xmm7, %xmm3, %xmm3

    # Sum the 4 XMM registers
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0

    # Horizontal add within XMM0 (sums the two doubles)
    vhaddpd %xmm0, %xmm0, %xmm0

.Lremainder:
    # Handle remaining elements (n % 16)
    and     $15, %rdi             # rdi = n % 16
    jz      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1         # Load x[i]
    vmulsd  (%rdx), %xmm1, %xmm1  # Multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0   # Accumulate
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Lreturn:
    # Clean upper YMM state to avoid AVX-SSE transition penalties in caller
    vzeroupper
    ret

.size dot, .-dot
