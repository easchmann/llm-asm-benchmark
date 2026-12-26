    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    # Scalar accumulator in xmm0
    xorps   %xmm0, %xmm0        # s = 0.0

    # Handle n <= 0 (shouldn't happen per spec)
    cmp     $0, %rdi
    jle     .Ldone

    # If n < 8, use scalar path
    cmp     $8, %rdi
    jl      .Lscalar

    # Vectorized path using AVX2 (256-bit, 4 doubles at a time)
    # We'll process 4 elements per iteration with AVX2
    # For better utilization, we can do 2 accumulators to avoid dependency chains

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator 1
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator 2

    # r8 = number of elements to process in vector loop (multiple of 8 for 2 accumulators)
    mov     %rdi, %r8
    and     $-8, %r8              # r8 = n & ~7, largest multiple of 8 <= n
    mov     %r8, %rcx             # rcx = vector loop count in elements
    xor     %rax, %rax            # index

.Lvector_loop:
    # Process 8 elements (2 ymm registers)
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 32(%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    add     $8, %rax
    cmp     %rax, %rcx
    jne     .Lvector_loop

    # Combine the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal sum of ymm0 (4 doubles)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # ymm1 = high 128 bits of ymm0
    vaddpd  %ymm1, %ymm0, %ymm0          # ymm0 = low + high halves
    vmovddup %xmm0, %xmm1                # xmm1 = (xmm0[0], xmm0[0])
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0 = xmm0[0] + xmm0[1] (stored in low bits)
    vzeroupper

    # Handle remainder (n % 8)
    mov     %rdi, %r8
    and     $7, %r8                     # remainder elements
    je      .Ldone

    # Update pointers to start of remainder
    lea     (%rsi,%rax,8), %rsi
    lea     (%rdx,%rax,8), %rdx
    mov     %r8, %rdi

.Lscalar:
    # rdi = remaining count, rsi = x, rdx = y, xmm0 = current sum
    xor     %rax, %rax
.Lscalar_loop:
    test    %rdi, %rdi
    jle     .Ldone
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    dec     %rdi
    jmp     .Lscalar_loop

.Ldone:
    ret
