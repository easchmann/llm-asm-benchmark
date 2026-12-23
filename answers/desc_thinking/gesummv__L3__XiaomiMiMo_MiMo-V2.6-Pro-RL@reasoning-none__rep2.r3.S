    .text
    .globl gesummv
gesummv:
    # System V Calling Convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    # Broadcast alpha and beta into YMM registers
    vbroadcastsd %xmm0, %ymm5
    vbroadcastsd %xmm1, %ymm6

    # Calculate chunk count (n / 4)
    movq %rdi, %r10
    shrq $2, %r10

    # Exit early if n < 4
    testq %r10, %r10
    jz .Lscalar_loop

.Lvector_loop:
    # Decrement chunk counter
    decq %r10

    # Calculate array offsets based on chunk index
    # offset_bytes = r10 * 32
    movq %r10, %rax
    shlq $5, %rax

    # Compute z = alpha * A * x
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%r8,%rax), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vmulpd %ymm5, %ymm2, %ymm2

    # Store intermediate result to tmp
    vmovupd %ymm2, (%rcx,%rax)

    # Compute u = beta * B * x
    vmovupd (%rdx,%rax), %ymm3
    vmovupd (%r8,%rax), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vmulpd %ymm6, %ymm3, %ymm3

    # Compute y = z + u
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax)

    testq %r10, %r10
    jnz .Lvector_loop

.Lscalar_loop:
    # Calculate vectorized element count: (n / 4) * 4
    movq %rdi, %r10
    shrq $2, %r10
    shlq $2, %r10

.Lscalar_iter:
    cmpq %rdi, %r10
    jge .Ldone

    movq %r10, %rax
    shlq $3, %rax

    # Compute scalar z = alpha * A[i] * x[i]
    movsd (%rsi,%rax), %xmm2
    movsd (%r8,%rax), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rcx,%rax)

    # Compute scalar u = beta * B[i] * x[i]
    movsd (%rdx,%rax), %xmm3
    movsd (%r8,%rax), %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3

    # Compute scalar y = z + u
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%rax)

    incq %r10
    jmp .Lscalar_iter

.Ldone:
    vzeroupper
    ret
