.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute half-steps = 2 * tsteps
    shlq    $1, %rdi                  # rdi = 2 * tsteps

    # r8 = 1 + ((n-2) & -4)  (exclusive upper bound for vector loop)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r8

    # r9 = n - 1  (exclusive upper bound for scalar loop)
    movq    %rsi, %r9
    decq    %r9

    # Load constant 3.0 into ymm2 (broadcast to all four lanes)
    vbroadcastsd three(%rip), %ymm2

.half_step_loop:
    # Vectorized part: i from 1 to r8-1, step 4
    movq    $1, %rax
    cmpq    %r8, %rax
    jge     .scalar_part

.vector_loop:
    # Load three overlapping vectors:
    #   ymm0 = src[i-1 .. i+2]   (address rdx + 8*rax - 8)
    #   ymm1 = src[i   .. i+3]   (address rdx + 8*rax)
    #   ymm3 = src[i+1 .. i+4]   (address rdx + 8*rax + 8)
    vmovupd -8(%rdx, %rax, 8), %ymm0
    vmovupd 0(%rdx, %rax, 8), %ymm1
    vmovupd 8(%rdx, %rax, 8), %ymm3

    # Sum the three vectors
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd  %ymm2, %ymm0, %ymm0

    # Store to dst[i .. i+3]
    vmovupd %ymm0, (%rcx, %rax, 8)

    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .vector_loop

.scalar_part:
    # Scalar loop: i from current rax to r9-1 (i < n-1)
    cmpq    %r9, %rax
    jge     .end_half_step

.scalar_loop:
    # Load src[i-1], src[i], src[i+1]
    vmovsd  -8(%rdx, %rax, 8), %xmm0
    vmovsd  0(%rdx, %rax, 8), %xmm1
    vmovsd  8(%rdx, %rax, 8), %xmm3

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0

    # Divide by 3.0 (xmm2 holds 3.0 from ymm2)
    vdivsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%rcx, %rax, 8)

    incq    %rax
    cmpq    %r9, %rax
    jl      .scalar_loop

.end_half_step:
    # Swap source and destination pointers
    xchgq   %rdx, %rcx

    # Decrement half-step counter
    decq    %rdi
    jnz     .half_step_loop

    # Clean up upper YMM state
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
three:
    .quad 0x4008000000000000   # double 3.0

