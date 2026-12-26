    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns xmm0 = dot product

    xorps   %xmm0, %xmm0          # s = 0.0
    xor     %rax, %rax            # i = 0

    # Check if n >= 8 for vectorized loop
    cmp     $8, %rdi
    jl      .Lscalar_loop_start   # If n < 8, go scalar

    # Vectorized loop using AVX2 (8 doubles at a time)
    mov     %rdi, %rcx
    shr     $3, %rcx              # rcx = n / 8 (number of 8-element chunks)
    mov     %rdi, %r8
    and     $7, %r8               # r8 = n % 8 (remainder)

    vxorps  %ymm0, %ymm0, %ymm0   # sum = 0 (8 accumulators)

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1  # load 8 x values
    vmovupd (%rdx,%rax,8), %ymm2  # load 8 y values
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $8, %rax
    dec     %rcx
    jnz     .Lvector_loop

    # Horizontal reduction of the 8 accumulators in ymm0
    vextractf128 $1, %ymm0, %xmm1  # high 4 doubles
    vaddpd  %xmm1, %xmm0, %xmm0    # add low and high 4 doubles
    # Now xmm0 has 4 accumulators: [a0+a4, a1+a5, a2+a6, a3+a7]
    vhaddpd %xmm0, %xmm0, %xmm0    # [a0+a4+a1+a5, a2+a6+a3+a7, ...]
    vhaddpd %xmm0, %xmm0, %xmm0    # [sum all 4, ...]
    # xmm0[0] now contains the total sum for vectorized portion

    # Handle remainder (if any)
    test    %r8, %r8
    jz      .Ldone

    # Scalar loop for remainder elements
    mov     %r8, %rcx             # loop counter = remainder

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1  # load x[i]
    mulsd   (%rdx,%rax,8), %xmm1  # multiply by y[i]
    addsd   %xmm1, %xmm0          # accumulate
    inc     %rax
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.Lscalar_loop_start:
    # Scalar loop for n < 8
    mov     %rdi, %rcx
.Lscalar_loop2:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    dec     %rcx
    jnz     .Lscalar_loop2
    ret

.size dot, .-dot
