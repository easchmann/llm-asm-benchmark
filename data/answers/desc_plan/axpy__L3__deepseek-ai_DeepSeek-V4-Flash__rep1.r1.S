.globl axpy
axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a (scalar in low 64 bits)
    #   rsi = x
    #   rdx = y

    # Broadcast a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Use r8 to hold original n for tail handling
    movq    %rdi, %r8
    movq    %rdi, %rcx

    # Number of full AVX2 vectors (4 doubles each)
    shrq    $2, %rcx
    je      .tail

.Lvector_loop:
    vmovupd (%rsi), %ymm1          # load 4 x values
    vmovupd (%rdx), %ymm2          # load 4 y values
    vfmadd231pd %ymm1, %ymm0, %ymm2  # ymm2 = ymm2 + a * x
    vmovupd %ymm2, (%rdx)          # store back to y
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.tail:
    # r8 still holds original n, we want n % 4
    movq    %r8, %rcx
    andq    $3, %rcx                # remainder count (0..3)

    # We need to rebroadcast a to xmm (2 lanes) for the SSE tail
    # Actually, for the tail we only use 2 doubles, so xmm0 is fine
    # Since we already broadcast to ymm0, the low 128 bits of ymm0
    # contain a broadcast to 2 doubles, which is what we need for xmm

    # Process pairs (2 doubles) if remainder >= 2
    cmpq    $2, %rcx
    jl      .last_one

    vmovupd (%rsi), %xmm1          # load 2 x values
    vmovupd (%rdx), %xmm2          # load 2 y values
    vfmadd231pd %xmm1, %xmm0, %xmm2  # xmm2 = xmm2 + a * x
    vmovupd %xmm2, (%rdx)          # store
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rcx

.last_one:
    cmpq    $1, %rcx
    jne     .done

    vmovsd  (%rsi), %xmm1          # load 1 x value
    vmovsd  (%rdx), %xmm2          # load 1 y value
    vfmadd231sd %xmm1, %xmm0, %xmm2  # xmm2 = xmm2 + a * x
    vmovsd  %xmm2, (%rdx)

.done:
    ret
