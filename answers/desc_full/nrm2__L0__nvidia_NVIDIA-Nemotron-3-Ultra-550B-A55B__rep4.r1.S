.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    // Arguments:
    // %rdi = n (long)
    // %rsi = x (const double *)
    // Return: %xmm0 = double

    // Handle small n (< 16) with scalar loop
    cmp     $16, %rdi
    jb      .L_scalar_only

    // Main vector loop: process 16 elements (4 YMM registers) per iteration
    // Zero 4 accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    // Loop counter: n / 16
    mov     %rdi, %rcx
    shr     $4, %rcx              // %rcx = n / 16

.L_vector_loop_16:
    // Load 4 vectors (16 doubles)
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    // Square
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    // Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi            // Advance pointer by 16 * 8 bytes
    dec     %rcx
    jnz     .L_vector_loop_16

    // Combine vector accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    // Remaining elements: n % 16
    and     $15, %rdi             // %rdi = n % 16
    test    %rdi, %rdi
    jz      .L_reduce             // No remainder, go to final reduction

.L_scalar_loop:
    // Scalar accumulation into low qword of xmm0 (part of ymm0)
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rdi
    jnz     .L_scalar_loop

.L_reduce:
    // Horizontal reduction of ymm0 (4 doubles) -> xmm0 (1 double)
    // ymm0 = [a3, a2, a1, a0] (high to low 64-bit lanes)
    // Extract high 128 bits (a3, a2) to xmm1
    vextractf128 $1, %ymm0, %xmm1
    // Add high 128 to low 128 (a1, a0) -> xmm0 = [a3+a1, a2+a0]
    vaddpd  %xmm1, %xmm0, %xmm0
    // Horizontal add pairs -> xmm0[63:0] = (a3+a1)+(a2+a0) = sum
    vhaddpd %xmm0, %xmm0, %xmm0

    // Square root of low 64 bits
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.L_scalar_only:
    // n < 16: zero accumulator and process all elements scalar
    vxorpd  %xmm0, %xmm0, %xmm0   // zeros xmm0 and upper 128 of ymm0
    jmp     .L_scalar_loop

.size nrm2, .-nrm2
