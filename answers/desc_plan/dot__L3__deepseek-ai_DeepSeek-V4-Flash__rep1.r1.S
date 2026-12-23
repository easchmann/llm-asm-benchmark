    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y

    # Zero accumulators
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1

    # Handle n < 4 immediately
    cmp $4, %rdi
    jl .remainder_only

    # Main vector loop: process floor(n/4) groups of 4 doubles
    mov %rdi, %rax          # rax = n
    shr $2, %rax            # rax = n / 4
    xor %rcx, %rcx          # counter = 0

.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm2    # scale 8 works: 4 doubles = 32 bytes, index*8 = offset
    vmovupd (%rdx,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    inc %rcx
    cmp %rax, %rcx
    jl .Lloop

    # After loop, %rcx == n/4
    # Add the 4-lane lanes together (horizontal sum)
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vpermilpd $0x01, %ymm0, %ymm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Handle remainder: n % 4
    mov %rdi, %rax
    and $3, %rax
    jz .done

    # Compute offset for remainder: after the vector block
    mov %rdi, %r8
    and $~3, %r8            # number of elements already processed
    shl $3, %r8             # bytes = processed*8
    add %r8, %rsi
    add %r8, %rdx

    # scalar loop for remainder
    xorpd %xmm1, %xmm1
.Lrem:
    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Lrem

    # add remainder result to main sum
    addsd %xmm1, %xmm0

    ret

.remainder_only:
    # n < 4, just scalar loop
    mov %rdi, %rax
    xorpd %xmm1, %xmm1
.Lrem2:
    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Lrem2
    movaps %xmm1, %xmm0

.done:
    ret
