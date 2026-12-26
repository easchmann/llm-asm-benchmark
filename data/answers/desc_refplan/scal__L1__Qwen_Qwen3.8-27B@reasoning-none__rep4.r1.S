    .globl scal
    .text
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    # System V: n in rdi, a in xmm0, x in rsi

    # Save n in rcx
    movq    %rdi, %rcx
    # Compute rax = n & -4 (floor to multiple of 4)
    movq    %rcx, %rax
    andq    $-4, %rax

    # If rax == 0, skip the vector loop
    cmpq    $0, %rax
    je      .Lscalar_loop

    # Vector loop: process 4 doubles at a time
    # ymm0 holds the broadcast of a
    # We need to broadcast xmm0 (which contains a in its low double) to ymm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

    # Set up loop index i = 0
    movq    $0, %r8      # r8 = i (element index, 0-based)

    # Compute the limit: while r8 < rax
.Lvector_loop:
    # Address: x + 8*r8
    leaq    (%rsi, %r8, 8), %rdx

    # Load 4 doubles
    vmovupd (%rdx), %ymm1
    # Multiply
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%rdx)

    # Increment by 4
    addq    $4, %r8
    # Compare r8 with rax
    cmpq    %rax, %r8
    jl      .Lvector_loop

    # After vector loop, continue scalar part from r8 (which equals rax)
    # Fall through to scalar loop with i = r8

    # Scalar loop: process remaining elements one at a time
.Lscalar_loop:
    # i is in r8 (could be 0 if rax was 0)
    # Loop while r8 < rcx (n)
    cmpq    %rcx, %r8
    jae     .Ldone

.Lscalar_iter:
    # x[r8] = a * x[r8]
    leaq    (%rsi, %r8, 8), %rdx
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $1, %r8
    cmpq    %rcx, %r8
    jl      .Lscalar_iter

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
