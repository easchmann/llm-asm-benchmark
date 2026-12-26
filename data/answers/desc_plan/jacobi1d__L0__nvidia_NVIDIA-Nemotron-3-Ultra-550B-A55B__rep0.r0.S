.section .rodata
.align 32
one_third:
    .double 0.33333333333333331483  # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved register
    pushq   %rbx

    # Load constant 1/3 into ymm0 (broadcast to 4 lanes) and xmm0 (scalar)
    vbroadcastsd one_third(%rip), %ymm0
    vmovq   %xmm0, %xmm0        # lower 64 bits of ymm0 already hold 1/3

    # Move tsteps to rbx (outer loop counter)
    movq    %rdi, %rbx          # rbx = tsteps

.outer_loop:
    # ==================== Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ====================
    # r8 = src pointer (A[1]), r9 = dst pointer (B[1]), r10 = element count (n-2)
    leaq    8(%rdx), %r8        # r8 = A + 1 (bytes: +8)
    leaq    8(%rcx), %r9        # r9 = B + 1
    movq    %rsi, %r10
    subq    $2, %r10            # r10 = n - 2

    # Vectorized loop: process 4 doubles per iteration while r10 >= 4
    cmpq    $4, %r10
    jl      .phase1_scalar

.phase1_vector:
    # Load three overlapping windows: left, center, right
    vmovupd -8(%r8), %ymm1      # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd (%r8), %ymm2        # A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 8(%r8), %ymm3       # A[i+1], A[i+2], A[i+3], A[i+4]

    # Sum: left + center + right
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to B[i..i+3]
    vmovupd %ymm1, (%r9)

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .phase1_vector

    # Scalar remainder loop for 0..3 elements
.phase1_scalar:
    testq   %r10, %r10
    jz      .phase2_setup

.phase1_scalar_loop:
    movsd   -8(%r8), %xmm1      # A[i-1]
    addsd   (%r8), %xmm1        # + A[i]
    addsd   8(%r8), %xmm1       # + A[i+1]
    mulsd   %xmm0, %xmm1        # * (1/3)
    movsd   %xmm1, (%r9)        # B[i]

    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .phase1_scalar_loop

    # ==================== Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ====================
.phase2_setup:
    # r8 = src pointer (B[1]), r9 = dst pointer (A[1]), r10 = n-2
    leaq    8(%rcx), %r8        # r8 = B + 1
    leaq    8(%rdx), %r9        # r9 = A + 1
    movq    %rsi, %r10
    subq    $2, %r10            # r10 = n - 2

    cmpq    $4, %r10
    jl      .phase2_scalar

.phase2_vector:
    vmovupd -8(%r8), %ymm1      # B[i-1]..B[i+2]
    vmovupd (%r8), %ymm2        # B[i]..B[i+3]
    vmovupd 8(%r8), %ymm3       # B[i+1]..B[i+4]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .phase2_vector

.phase2_scalar:
    testq   %r10, %r10
    jz      .outer_loop_done

.phase2_scalar_loop:
    movsd   -8(%r8), %xmm1      # B[i-1]
    addsd   (%r8), %xmm1        # + B[i]
    addsd   8(%r8), %xmm1       # + B[i+1]
    mulsd   %xmm0, %xmm1        # * (1/3)
    movsd   %xmm1, (%r9)        # A[i]

    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .phase2_scalar_loop

    # End of one time step
.outer_loop_done:
    decq    %rbx
    jnz     .outer_loop

    # Epilogue
    vzeroupper
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
