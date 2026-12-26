.globl axpy
.type axpy, @function

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone              # if n <= 0, return

    # Broadcast a into all lanes of a vector register
    vbroadcastsd %xmm0, %ymm2   # ymm2 = {a, a, a, a}

    xorl    %eax, %eax          # i = 0

    # Check for vectorizable length (multiples of 4)
    movq    %rdi, %r8
    andq    $-4, %r8            # r8 = n & ~3 (largest multiple of 4 ≤ n)
    cmpq    $4, %r8
    jl      .Lscalar            # if < 4 elements, skip vector loop

    # Vector loop: process 4 doubles per iteration
.Lvector:
    vmovupd (%rsi,%rax,8), %ymm0   # load 4 x[i] values
    vmovupd (%rdx,%rax,8), %ymm1   # load 4 y[i] values
    vfmadd231pd %ymm2, %ymm0, %ymm1  # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx,%rax,8)   # store result back
    addq    $4, %rax               # i += 4
    cmpq    %r8, %rax              # check if done with vector part
    jl      .Lvector

    # Handle remaining elements scalar
.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm3   # load x[i]
    vmulsd  %xmm0, %xmm3, %xmm3    # a * x[i]
    vaddsd  (%rdx,%rax,8), %xmm3, %xmm3  # + y[i]
    vmovsd  %xmm3, (%rdx,%rax,8)   # store y[i]
    incq    %rax                   # i++
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper                      # clear upper vector state (optional but good)
    ret

.size axpy, .-axpy
