.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute half-steps = 2 * tsteps
    shl     rdi, 1                  # rdi = 2 * tsteps

    # r8 = 1 + ((n-2) & -4)  (exclusive upper bound for vector loop)
    mov     rax, rsi
    sub     rax, 2
    and     rax, -4
    add     rax, 1
    mov     r8, rax

    # r9 = n - 1  (exclusive upper bound for scalar loop)
    mov     r9, rsi
    dec     r9

    # Load constant 3.0 into ymm2 (broadcast to all four lanes)
    vbroadcastsd ymm2, three(%rip)

.half_step_loop:
    # Vectorized part: i from 1 to r8-1, step 4
    mov     rax, 1
    cmp     rax, r8
    jge     .scalar_part

.vector_loop:
    # Load three overlapping vectors:
    #   ymm0 = src[i-1 .. i+2]   (address rdx + 8*rax - 8)
    #   ymm1 = src[i   .. i+3]   (address rdx + 8*rax)
    #   ymm3 = src[i+1 .. i+4]   (address rdx + 8*rax + 8)
    vmovupd ymm0, [rdx + rax*8 - 8]
    vmovupd ymm1, [rdx + rax*8]
    vmovupd ymm3, [rdx + rax*8 + 8]

    # Sum the three vectors
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm3

    # Divide by 3.0
    vdivpd  ymm0, ymm0, ymm2

    # Store to dst[i .. i+3]
    vmovupd [rcx + rax*8], ymm0

    add     rax, 4
    cmp     rax, r8
    jl      .vector_loop

.scalar_part:
    # Scalar loop: i from current rax to r9-1 (i < n-1)
    cmp     rax, r9
    jge     .end_half_step

.scalar_loop:
    # Load src[i-1], src[i], src[i+1]
    vmovsd  xmm0, [rdx + rax*8 - 8]
    vmovsd  xmm1, [rdx + rax*8]
    vmovsd  xmm3, [rdx + rax*8 + 8]

    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm3

    # Divide by 3.0 (xmm2 holds 3.0 from ymm2)
    vdivsd  xmm0, xmm0, xmm2

    vmovsd  [rcx + rax*8], xmm0

    inc     rax
    cmp     rax, r9
    jl      .scalar_loop

.end_half_step:
    # Swap source and destination pointers
    xchg    rdx, rcx

    # Decrement half-step counter
    dec     rdi
    jnz     .half_step_loop

    # Clean up upper YMM state
    vzeroupper
    ret

.section .rodata
.align 8
three:
    .quad 0x4008000000000000   # double 3.0

.size jacobi1d, .-jacobi1d
