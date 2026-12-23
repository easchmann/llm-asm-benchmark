.globl axpy
.type axpy, @function

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone              # if n <= 0, return

    # Preserve a in xmm5 for scalar tail
    vmovapd %xmm0, %xmm5
    
    # Broadcast a into all lanes of a vector register
    vbroadcastsd %xmm0, %ymm2   # ymm2 = {a, a, a, a}

    xorl    %eax, %eax          # i = 0

    # Check for vectorizable length (multiples of 4)
    movq    %rdi, %r8
    andq    $-4, %r8            # r8 = n & ~3 (largest multiple of 4 ≤ n)
    cmpq    $4, %r8
    jl      .Lscalar_start      # if < 4 elements, skip vector loop

    # Vector loop: process 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm0   # load 4 x[i] values
    vmovupd (%rdx,%rax,8), %ymm1   # load 4 y[i] values
    vfmadd231pd %ymm2, %ymm0, %ymm1  # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx,%rax,8)   # store result back
    addq    $4, %rax               # i += 4
    cmpq    %r8, %rax              # check if done with vector part
    jl      .Lvector_loop
    
    # Handle remaining elements scalar
.Lscalar_start:
    cmpq    %rdi, %rax
    jge     .Ldone
    
.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm3   # load x[i]
    vmulsd  %xmm5, %xmm3, %xmm4    # a * x[i] (using saved a in xmm5)
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4  # + y[i]
    vmovsd  %xmm4, (%rdx,%rax,8)   # store y[i]
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
