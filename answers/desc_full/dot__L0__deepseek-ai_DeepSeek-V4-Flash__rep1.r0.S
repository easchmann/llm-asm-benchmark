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

    vxorps  %ymm0, %ymm0, %ymm0   # sum = 0 (8 elements)

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1  # load 8 x values
    vmovupd (%rdx,%rax,8), %ymm2  # load 8 y values
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $8, %rax
    dec     %rcx
    jnz     .Lvector_loop

    # Reduce the 8 accumulators to one scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %xmm0, %xmm0          # truncate to xmm0 (scalar)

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
    # Scalar loop for n < 8, but also reuse for remainder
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
