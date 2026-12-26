.section .text
.globl dot
.type dot, @function
dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # Return value in xmm0

    # Handle small n (1-3) with scalar code
    cmp $4, %rdi
    jl .L_scalar_only

    # Main vector loop (AVX, 4 doubles per iteration)
    vxorpd %ymm0, %ymm0, %ymm0        # Zero accumulator
    mov %rdi, %rcx
    shr $2, %rcx                      # rcx = n / 4

.L_vec_loop:
    vmovupd (%rsi), %ymm1             # Load 4 doubles from x
    vmovupd (%rdx), %ymm2             # Load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1        # Multiply x * y
    vaddpd %ymm1, %ymm0, %ymm0        # Accumulate
    add $32, %rsi                     # Advance x pointer (4 * 8)
    add $32, %rdx                     # Advance y pointer
    dec %rcx
    jnz .L_vec_loop

    # Horizontal reduction of ymm0 (4 doubles) -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits (elements 2,3)
    vaddpd %xmm1, %xmm0, %xmm0        # Add high to low (elements 0+2, 1+3)
    vpermilpd $1, %xmm0, %xmm1        # Swap the two doubles in xmm0
    vaddsd %xmm1, %xmm0, %xmm0        # Add the two partial sums -> result in xmm0[0]

    # Process remainder elements (n % 4)
    and $3, %rdi                      # rdi = n % 4
    jz .L_return

.L_scalar_add:
    vmovsd (%rsi), %xmm1              # Load x[i]
    vmovsd (%rdx), %xmm2              # Load y[i]
    vmulsd %xmm2, %xmm1, %xmm1        # x[i] * y[i]
    vaddsd %xmm1, %xmm0, %xmm0        # Accumulate
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar_add

.L_return:
    ret

.L_scalar_only:
    # n is 1, 2, or 3
    vxorpd %xmm0, %xmm0, %xmm0        # Zero accumulator
    jmp .L_scalar_add

.size dot, .-dot
