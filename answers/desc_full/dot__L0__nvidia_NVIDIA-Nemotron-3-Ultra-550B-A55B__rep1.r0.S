.section .text
.globl dot
.type dot, @function
dot:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # Return: xmm0 = double

    # Save n for remainder calculation
    mov     %rdi, %rax

    # Calculate remainder (n % 16) and main loop count (n / 16)
    and     $15, %rax              # rax = remainder count (0-15)
    shr     $4, %rdi               # rdi = vector loop count (n / 16)

    # Initialize 4 vector accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    test    %rdi, %rdi
    jz      .Lremainder            # Skip vector loop if n < 16

.Lvector_loop:
    # Process 16 doubles (4 x YMM registers) per iteration
    # Accumulator 0
    vmovupd 0(%rsi), %ymm4
    vmulpd  0(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # Accumulator 1
    vmovupd 32(%rsi), %ymm4
    vmulpd  32(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # Accumulator 2
    vmovupd 64(%rsi), %ymm4
    vmulpd  64(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # Accumulator 3
    vmovupd 96(%rsi), %ymm4
    vmulpd  96(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    # Advance pointers by 128 bytes (16 doubles * 8 bytes)
    add     $128, %rsi
    add     $128, %rdx

    dec     %rdi
    jnz     .Lvector_loop

.Lremainder:
    # Reduce 4 vector accumulators (ymm0-ymm3) into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal reduction of ymm0 (4 doubles) to scalar in xmm0
    # Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0

    # Add high 64 bits to low 64 bits
    vmovhlps     %xmm0, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0

    # Scalar cleanup for remaining elements (0-15)
    test    %rax, %rax
    jz      .Ldone

    mov     %rax, %rcx             # rcx = remainder count

.Lscalar_loop:
    movsd   (%rsi), %xmm1          # Load x[i]
    mulsd   (%rdx), %xmm1          # Multiply by y[i]
    addsd   %xmm1, %xmm0           # Accumulate
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    # Result in xmm0 (low 64 bits)
    ret

.size dot, .-dot
