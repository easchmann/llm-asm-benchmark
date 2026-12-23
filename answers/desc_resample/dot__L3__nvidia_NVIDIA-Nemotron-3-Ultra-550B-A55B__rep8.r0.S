.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Return:
    #   xmm0 = sum(x[i] * y[i])

    # Zero two 256-bit accumulators for instruction-level parallelism
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    mov     %rdi, %rcx            # rcx = n
    shr     $3, %rcx              # rcx = n / 8 (iterations for 8-element loop)
    jz      .L_remainder_8        # Skip main loop if n < 8

    xor     %rax, %rax            # rax = element index (multiple of 8)

.L_loop_8:
    # Process first 4 elements (accumulator ymm0)
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Process next 4 elements (accumulator ymm1)
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 32(%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    add     $8, %rax
    dec     %rcx
    jnz     .L_loop_8

    # Combine the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

.L_remainder_8:
    # Handle remaining n % 8 elements
    mov     %rdi, %rcx
    and     $7, %rcx              # rcx = n % 8
    jz      .L_hadd               # No remainder

    cmp     $4, %rcx
    jl      .L_remainder_4        # Less than 4 remaining

    # Process 4 elements with 256-bit load
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    sub     $4, %rcx

.L_remainder_4:
    test    %rcx, %rcx
    jz      .L_hadd

    cmp     $2, %rcx
    jl      .L_remainder_1

    # Process 2 elements with 128-bit load
    vmovupd (%rsi,%rax,8), %xmm2
    vmovupd (%rdx,%rax,8), %xmm3
    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0   # Add to low 128 bits of ymm0
    add     $2, %rax
    sub     $2, %rcx

.L_remainder_1:
    test    %rcx, %rcx
    jz      .L_hadd

    # Process 1 element with scalar load
    vmovsd  (%rsi,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.L_hadd:
    # Horizontal reduction of ymm0 (4 doubles in low 128, 4 in high 128)
    # Extract high 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add high 128 to low 128 -> xmm0 contains 2 partial sums
    vaddpd  %xmm1, %xmm0, %xmm0
    # Horizontal add within xmm0 -> both lanes contain total sum
    vhaddpd %xmm0, %xmm0, %xmm0
    # Result is in low 64 bits of xmm0 (return register)
    ret

.size dot, .-dot
