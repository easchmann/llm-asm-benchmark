.globl axpy
.type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Compute number of vector iterations: n & -4
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n rounded down to multiple of 4

    # Broadcast a to ymm0 (all 4 doubles)
    vbroadcastsd %xmm0, %ymm0

    # Vector loop
    xorq    %rcx, %rcx          # i = 0
    cmpq    %rax, %rcx
    jge     .L_scalar           # if no vector iterations, skip

.L_vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)   # store back to y[i..i+3]

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_vector_loop

.L_scalar:
    # Scalar loop for remaining elements
    cmpq    %rdi, %rcx
    jge     .L_done

.L_scalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1   # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1    # a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # + y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)   # store to y[i]

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .L_scalar_loop

.L_done:
    vzeroupper
    ret

.size axpy, .-axpy
