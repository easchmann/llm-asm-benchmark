.section .text
.globl dot
.type dot, @function
dot:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0

    mov     %rdi, %rcx            # rcx = n
    vxorpd  %xmm0, %xmm0, %xmm0   # Scalar accumulator (return register)
    vxorpd  %ymm1, %ymm1, %ymm1   # Vector accumulator (AVX2, 4 doubles)

    cmp     $4, %rcx
    jl      .L_scalar_cleanup     # If n < 4, skip vector loop

    # Main vector loop: process 4 doubles per iteration
    xor     %rax, %rax            # Index / byte offset counter (elements * 8)
    shr     $2, %rcx              # rcx = n / 4 (iteration count)
    jz      .L_vector_done        # Safety check

.L_vector_loop:
    vmovupd (%rsi,%rax,8), %ymm2      # Load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm3      # Load 4 doubles from y
    vmulpd  %ymm3, %ymm2, %ymm2       # ymm2 = x * y
    vaddpd  %ymm2, %ymm1, %ymm1       # Accumulate
    add     $4, %rax                  # Advance by 4 elements
    dec     %rcx
    jnz     .L_vector_loop

.L_vector_done:
    # Horizontal reduction of ymm1 (4 doubles) -> xmm0 (1 double)
    vextractf128 $1, %ymm1, %xmm2     # Extract high 128 bits (doubles 2,3)
    vaddpd  %xmm2, %xmm1, %xmm1       # Add high to low (doubles 0+2, 1+3)
    vhaddpd %xmm1, %xmm1, %xmm1       # Horizontal add pairs -> [sum, sum]
    vmovsd  %xmm1, %xmm0              # Move low 64 bits (sum) to return register

    # Handle remainder (n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx                  # rcx = n % 4
    jz      .L_done

    # Advance pointers past vector-processed elements
    lea     (%rsi,%rax,8), %rsi
    lea     (%rdx,%rax,8), %rdx

.L_scalar_cleanup:
    # Scalar loop for remainder (1 to 3 iterations)
    # xmm0 holds current sum
.L_scalar_loop:
    vmovsd  (%rsi), %xmm1             # Load x[i]
    vmulsd  (%rdx), %xmm1, %xmm1      # Multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0       # Accumulate
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .L_scalar_loop

.L_done:
    ret
.size dot, .-dot
