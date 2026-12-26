.section .text
.global jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Register mapping (System V AMD64 ABI)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp         # tsteps
    movq    %rsi, %rbx         # n
    movq    %rdx, %r12         # A
    movq    %rcx, %r13         # B

    # n is at least 3. Compute n2 = n - 2 (number of interior rows/columns)
    movq    %rbx, %r14
    subq    $2, %r14           # r14 = n2
    testq   %r14, %r14
    jle     .Lend              # no interior points (should not happen for n>=3)

    # Precompute n * 8 (row stride in bytes)
    leaq    (%rbx,%rbx,4), %r15
    salq    $1, %r15           # r15 = n * 8

    # Broadcast constant 0.2 into YMM register
    vmovss  .LC0(%rip), %xmm0
    vbroadcastss %xmm0, %ymm14

    # Precompute negative row stride for north neighbor addressing
    negq    %r15
    movq    %r15, %r9          # r9 = -n*8 (negative stride)

    # Restore positive stride in r15
    negq    %r15               # r15 = n*8

.Louter_loop:
    # -------- Phase 1: B = 0.2 * (A + neighbors) --------
    # Outer loop over interior rows i = 1 .. n-2 (mapped to 0 .. n2-1)
    xorq    %r8, %r8           # i index (0 .. n2-1)
.Li_loop1:
    # Base address of current row in A (i+1 because border)
    leaq    (%r12,%r8,8), %rax         # A + i*8
    addq    %r15, %rax                 # A + (i+1)*n*8
    # Base address of current row in B
    leaq    (%r13,%r8,8), %rbx         # B + i*8
    addq    %r15, %rbx                 # B + (i+1)*n*8

    # Pointers for neighbor rows in A
    leaq    -8(%rax), %r10             # A[i][j-1] start (west)
    leaq    8(%rax), %r11              # A[i][j+1] start (east)
    leaq    (%rax,%r9), %rdi           # A[i-1][j] start (north) using negative stride

    # Process 4 doubles per iteration (AVX2 256-bit)
    xorq    %rsi, %rsi                 # j index (0 .. n2-1)
.Lj_loop1:
    # Load center, west, east, north, south
    vmovupd (%rax,%rsi,8), %ymm0       # center
    vmovupd (%r10,%rsi,8), %ymm1       # west
    vmovupd (%r11,%rsi,8), %ymm2       # east
    vmovupd (%rdi,%rsi,8), %ymm3       # north
    # South: center + n*8
    leaq    (%rax,%r15), %rdx
    vmovupd (%rdx,%rsi,8), %ymm4       # south

    # Sum neighbors
    vaddpd  %ymm1, %ymm0, %ymm0        # center + west
    vaddpd  %ymm2, %ymm0, %ymm0        # + east
    vaddpd  %ymm3, %ymm0, %ymm0        # + north
    vaddpd  %ymm4, %ymm0, %ymm0        # + south

    # Multiply by 0.2
    vmulpd  %ymm14, %ymm0, %ymm0

    # Store to B
    vmovupd %ymm0, (%rbx,%rsi,8)

    addq    $4, %rsi
    cmpq    %r14, %rsi
    jl      .Lj_loop1

    # Increment row
    incq    %r8
    cmpq    %r14, %r8
    jl      .Li_loop1

    # -------- Phase 2: A = 0.2 * (B + neighbors) --------
    # Same structure, but read from B, write to A
    xorq    %r8, %r8
.Li_loop2:
    leaq    (%r13,%r8,8), %rax         # B + i*8
    addq    %r15, %rax                 # B + (i+1)*n*8
    leaq    (%r12,%r8,8), %rbx         # A + i*8
    addq    %r15, %rbx                 # A + (i+1)*n*8

    leaq    -8(%rax), %r10             # west
    leaq    8(%rax), %r11              # east
    leaq    (%rax,%r9), %rdi           # north

    xorq    %rsi, %rsi
.Lj_loop2:
    vmovupd (%rax,%rsi,8), %ymm0       # center
    vmovupd (%r10,%rsi,8), %ymm1       # west
    vmovupd (%r11,%rsi,8), %ymm2       # east
    vmovupd (%rdi,%rsi,8), %ymm3       # north
    leaq    (%rax,%r15), %rdx
    vmovupd (%rdx,%rsi,8), %ymm4       # south

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%rbx,%rsi,8)

    addq    $4, %rsi
    cmpq    %r14, %rsi
    jl      .Lj_loop2

    incq    %r8
    cmpq    %r14, %r8
    jl      .Li_loop2

    # Decrement tsteps and loop
    decq    %rbp
    jnz     .Louter_loop

.Lend:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 4
.LC0:
    .long 0x3ccccccd   # 0.2 in IEEE-754 single precision

.section .text
.size jacobi2d, . - jacobi2d
