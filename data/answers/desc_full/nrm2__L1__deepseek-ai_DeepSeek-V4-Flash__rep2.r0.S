/* nrm2: compute Euclidean norm of a vector */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #
    # Return: xmm0 = sqrt(sum(x[i]^2))

    xor     %eax, %eax              # clear sum accumulator for scalar tail
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0 (accumulator for 4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1    # ymm1 = 0 (accumulator for next 4)

    # Determine number of 8-element chunks (AVX2 processes 4 doubles at a time,
    # but we can use two accumulators to reduce dependency chains)
    mov     %rdi, %rcx
    shr     $3, %rcx               # number of groups of 8
    jz      .Lhandle_remaining    # if fewer than 8 elements, go scalar

.Lloop8:
    vmovupd (%rsi), %ymm2          # load 4 doubles
    vmovupd 32(%rsi), %ymm3        # load next 4 doubles
    vfmadd231pd %ymm2, %ymm2, %ymm0   # ymm0 += ymm2^2
    vfmadd231pd %ymm3, %ymm3, %ymm1   # ymm1 += ymm3^2
    add     $64, %rsi              # advance pointer by 8 doubles
    dec     %rcx
    jnz     .Lloop8

    # Combine the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal sum of the 4 lanes in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 now has sum of all 8*x processed

    # Now handle remaining elements (n % 8)
.Lhandle_remaining:
    mov     %rdi, %rcx
    and     $7, %rcx               # n % 8
    xorps   %xmm1, %xmm1            # scalar accumulator
    test    %rcx, %rcx
    jz      .Ldone                  # no remaining

.Lscalar_loop:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop

    # Add scalar sum to vector sum
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldone:
    # Compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
