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

.L_vector_loop:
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
    jnz     .L_vector_loop

    // Combine vector accumulators into ymm0 (4 lanes: sum of i%4==0,1,2,3)
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    // Remaining elements: n % 16
    and     $15, %rdi             // %rdi = n % 16
    test    %rdi, %rdi
    jz      .L_reduce             // No remainder, go to final reduction

    // Remainder handling: accumulate into 4 slots modulo 4
    sub     $32, %rsp             // 4 * 8 bytes for remainder sums
    vxorpd  %xmm4, %xmm4, %xmm4   // Use xmm4 as zero (ymm4 is free)
    vmovupd %xmm4, (%rsp)         // Zero first two slots
    vmovupd %xmm4, 16(%rsp)       // Zero last two slots

    mov     %rdi, %rcx            // Remainder count
    xor     %rax, %rax            // Lane index 0..3

.L_rem_loop:
    vmovsd  (%rsi), %xmm1         // Load element
    vmulsd  %xmm1, %xmm1, %xmm1   // Square
    vmovsd  (%rsp,%rax,8), %xmm2  // Load current sum for this lane
    vaddsd  %xmm1, %xmm2, %xmm2   // Add squared value
    vmovsd  %xmm2, (%rsp,%rax,8)  // Store back
    add     $8, %rsi
    inc     %rax
    and     $3, %rax              // Modulo 4
    dec     %rcx
    jnz     .L_rem_loop

    // Load remainder sums and add to ymm0 lanes
    // Load two pairs: [s0, s1] and [s2, s3]
    vmovupd (%rsp), %xmm1         // s0, s1
    vmovupd 16(%rsp), %xmm2       // s2, s3

    // Combine into YMM: low 128 = %xmm1, high 128 = %xmm2
    vmovapd %xmm1, %xmm1          // Ensure low 128 of %ymm1 = %xmm1 (zeroes high 128)
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0

    add     $32, %rsp

.L_reduce:
    // Horizontal reduction of ymm0 (4 doubles) -> xmm0 (1 double)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    // Square root of low 64 bits
    vsqrtsd      %xmm0, %xmm0, %xmm0
    ret

.L_scalar_only:
    // n < 16: zero accumulator and process all elements scalar
    vxorpd  %ymm0, %ymm0, %ymm0   // Zero ymm0 (all 4 lanes)

.L_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   // Accumulate in low 64 of ymm0
    add     $8, %rsi
    dec     %rdi
    jnz     .L_scalar_loop

    jmp     .L_reduce

.size nrm2, .-nrm2
