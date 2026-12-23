.section .rodata
.align 8
one_third:
    .quad 0x3FD5555555555555   # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers we use for limits
    pushq   %r12
    pushq   %r13

    # Load constant 1/3 into ymm0 (broadcast to all 4 lanes)
    vmovsd  one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Copy arguments to caller-saved registers for the outer loop
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r8          # tsteps counter
    movq    %rsi, %r9          # n
    movq    %rdx, %r10         # A
    movq    %rcx, %r11         # B

    # Precompute loop limits (n-5 for vector, n-2 for scalar)
    movq    %r9, %r12
    subq    $5, %r12           # vector_limit = n-5
    movq    %r9, %r13
    subq    $2, %r13           # scalar_limit = n-2

.outer_loop:
    # ---------------------------------------------------------
    # First kernel: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ---------------------------------------------------------
    # Vectorized part (process 4 doubles per iteration)
    movq    $1, %rax           # i = 1
    cmpq    %r12, %rax
    jg      .scalar_B          # skip vector loop if n-5 < 1

.vector_loop_B:
    # Load A[i-1], A[i], A[i+1] (each 4 doubles = 32 bytes)
    vmovupd -8(%r10,%rax,8), %ymm1   # A[i-1 .. i+2]
    vmovupd (%r10,%rax,8), %ymm2     # A[i .. i+3]
    vmovupd 8(%r10,%rax,8), %ymm3    # A[i+1 .. i+4]

    # Sum and scale by 1/3
    vaddpd  %ymm2, %ymm1, %ymm1      # ymm1 = ymm1 + ymm2
    vaddpd  %ymm3, %ymm1, %ymm1      # ymm1 = ymm1 + ymm3
    vmulpd  %ymm0, %ymm1, %ymm1      # ymm1 = ymm1 * (1/3)

    # Store to B[i .. i+3]
    vmovupd %ymm1, (%r11,%rax,8)

    addq    $4, %rax                 # i += 4
    cmpq    %r12, %rax
    jle     .vector_loop_B

.scalar_B:
    # Scalar cleanup for remaining indices (i up to n-2)
    cmpq    %r13, %rax
    jg      .done_B

.scalar_loop_B:
    vmovsd  -8(%r10,%rax,8), %xmm1   # A[i-1]
    vaddsd  (%r10,%rax,8), %xmm1, %xmm1
    vaddsd  8(%r10,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rax,8)     # B[i]

    incq    %rax
    cmpq    %r13, %rax
    jle     .scalar_loop_B

.done_B:
    # ---------------------------------------------------------
    # Second kernel: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ---------------------------------------------------------
    # Vectorized part (swap roles of A and B: source = r11, dest = r10)
    movq    $1, %rax           # i = 1
    cmpq    %r12, %rax
    jg      .scalar_A

.vector_loop_A:
    vmovupd -8(%r11,%rax,8), %ymm1   # B[i-1 .. i+2]
    vmovupd (%r11,%rax,8), %ymm2     # B[i .. i+3]
    vmovupd 8(%r11,%rax,8), %ymm3    # B[i+1 .. i+4]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r10,%rax,8)     # store to A[i]

    addq    $4, %rax
    cmpq    %r12, %rax
    jle     .vector_loop_A

.scalar_A:
    cmpq    %r13, %rax
    jg      .done_A

.scalar_loop_A:
    vmovsd  -8(%r11,%rax,8), %xmm1
    vaddsd  (%r11,%rax,8), %xmm1, %xmm1
    vaddsd  8(%r11,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rax,8)

    incq    %rax
    cmpq    %r13, %rax
    jle     .scalar_loop_A

.done_A:
    # Decrement tsteps and loop
    decq    %r8
    jnz     .outer_loop

    # Restore callee-saved registers and return
    popq    %r13
    popq    %r12
    ret

.size jacobi1d, .-jacobi1d
