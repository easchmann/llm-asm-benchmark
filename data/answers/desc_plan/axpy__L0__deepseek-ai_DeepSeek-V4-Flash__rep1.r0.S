    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # Check if n >= 4 for AVX loop
    movq    %rdi, %rcx              # rcx = n
    andq    $~3, %rcx               # rcx = n_full (largest multiple of 4 <= n)
    jz      .Lhandle_remainder      # if n_full == 0, skip AVX loop

    # Broadcast a into ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute number of AVX iterations
    shrq    $2, %rcx                # rcx = n_iter = n_full / 4

    # Set up pointers for AVX loop
    movq    %rsi, %r8               # r8 = x pointer
    movq    %rdx, %r9               # r9 = y pointer

.Lavx_loop:
    # Load 4 doubles from x and y
    vmovupd (%r8), %ymm1            # ymm1 = x[i..i+3]
    vmovupd (%r9), %ymm2            # ymm2 = y[i..i+3]

    # Compute a*x + y
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = a * x[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1     # ymm1 = a*x + y

    # Store result back to y
    vmovupd %ymm1, (%r9)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r8
    addq    $32, %r9

    # Decrement loop counter and loop if necessary
    decq    %rcx
    jnz     .Lavx_loop

.Lhandle_remainder:
    # Compute remainder: n & 3
    movq    %rdi, %rcx
    andq    $3, %rcx

    # Handle SSE (2 doubles) if remainder >= 2
    cmpq    $2, %rcx
    jl      .Lcheck_scalar

    # Broadcast a into xmm for SSE (use shufpd on low 64-bit)
    movshdup %xmm0, %xmm1           # xmm1 = [a, a] (replicate low 64-bit to both)
    # Alternatively: vpermilpd $0, %xmm0, %xmm1
    # But movshdup works and is valid SSE2

    # Load 2 doubles from x and y
    movupd  (%rsi), %xmm2           # xmm2 = x[i..i+1]
    movupd  (%rdx), %xmm3           # xmm3 = y[i..i+1]

    # Compute a*x + y
    mulpd   %xmm1, %xmm2            # xmm2 = a * x
    addpd   %xmm3, %xmm2            # xmm2 = a*x + y

    # Store result
    movupd  %xmm2, (%rdx)

    # Advance pointers by 16 bytes
    addq    $16, %rsi
    addq    $16, %rdx

    # Decrease remainder count by 2
    subq    $2, %rcx

.Lcheck_scalar:
    # Handle remaining 1 element if remainder == 1
    testq   %rcx, %rcx
    jz      .Ldone

    # Scalar: y[0] = a * x[0] + y[0]
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)

.Ldone:
    # Return (no callee-saved registers used, no stack adjustments)
    ret
    .size axpy, .-axpy
