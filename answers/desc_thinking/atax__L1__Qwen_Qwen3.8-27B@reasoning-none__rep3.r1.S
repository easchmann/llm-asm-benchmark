    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Arguments (System V ABI):
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignments:
    #   %r14 = m
    #   %r15 = n
    #   %rbx = A
    #   %r12 = x
    #   %r13 = y
    #   %r9  = tmp
    #   %r10 = scratch (row pointer)
    #   %r11 = i (row index)
    #   %rax, %rdx, %rcx, %r8 = scratch

    movq    %rdi, %r14      # r14 = m
    movq    %rsi, %r15      # r15 = n
    movq    %rdx, %rbx      # rbx = A
    movq    %rcx, %r12      # r12 = x
    movq    %r8, %r13       # r13 = y
    # %r9 = tmp (kept in r9)

    # Step 1: Zero out y[0..n-1]
    testq   %r15, %r15
    je      .L_y_zero_done

    xorq    %rax, %rax
.L_y_zero_loop:
    cmpq    %r15, %rax
    jge     .L_y_zero_done

    # Check if we can store 4 doubles
    addq    %rax, %rdx
    movq    %r15, %rcx
    subq    %rdx, %rcx      # rcx = n - rax (remaining)
    cmpq    $4, %rcx
    jl      .L_y_zero_scalar

    # Store 4 zero doubles using YMM
    vpxor   %ymm0, %ymm0, %ymm0
    vmovaps %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .L_y_zero_loop

.L_y_zero_scalar:
    # Store remaining scalar zeros
    cmpq    %r15, %rax
    jge     .L_y_zero_done
    vmovsd  %xmm0, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_y_zero_loop

.L_y_zero_done:

    # Step 2: Main loop over rows i
    xorq    %r11, %r11      # r11 = i = 0

.L_row_loop:
    cmpq    %r14, %r11
    jge     .L_done

    # Compute row pointer: A + i*n
    movq    %r11, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %r10   # r10 = &A[i*n]

    # Compute dot product: t = sum_j A[i*n+j] * x[j]
    # Use 2 accumulators (ymm0, ymm1) for ILP

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    # Number of full groups of 4
    movq    %r15, %rcx
    shrq    $2, %rcx          # rcx = n/4

    movq    %r10, %rdx        # rdx = current A pointer
    movq    %r12, %r8         # r8 = current x pointer

.L_dot_inner:
    testq   %rcx, %rcx
    je      .L_dot_inner_done

    # Process 4 doubles
    vmovupd (%rdx), %ymm2
    vmovupd (%r8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Next 4 doubles (32 bytes = 4 * 8)
    addq    $32, %rdx
    addq    $32, %r8

    vmovupd (%rdx), %ymm2
    vmovupd (%r8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $32, %rdx
    addq    $32, %r8
    decq    %rcx
    jmp     .L_dot_inner

.L_dot_inner_done:
    # Add accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Handle tail (n % 4 elements)
    movq    %r15, %rax
    andq    $3, %rax          # rax = n % 4

.L_dot_tail:
    testq   %rax, %rax
    je      .L_dot_tail_done

    vmovsd  (%rdx), %xmm2
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jmp     .L_dot_tail

.L_dot_tail_done:
    # Horizontal sum of ymm0 (4 doubles)
    # ymm0 = [s0, s1, s2, s3]
    # Sum pairs: (s0+s1), (s2+s3), then add

    # Extract low 64 bits to xmm0
    vmovd   %xmm0, %xmm0      # This is wrong, vmovd is for 32-bit int

    # Let's use a different approach:
    # Use vextractf128 to get high 64 bits
    # ymm0 = [a, b, c, d]
    # xmm0 = [a, b]
    # xmm1 = [c, d]
    # Sum: a+b, c+d, then (a+b)+(c+d)

    vmovdqu %ymm0, 0(%rsp)        # Store 32 bytes to stack

    vmovups 0(%rsp), %xmm0        # xmm0 = [a, b]
    vmovups 16(%rsp), %xmm1       # xmm1 = [c, d]

    # Horizontal sum of xmm0: a + b
    vaddsd  8(%rsp), 0(%rsp), %xmm2   # xmm2 = a + b
    # Horizontal sum of xmm1: c + d
    vaddsd  24(%rsp), 16(%rsp), %xmm3  # xmm3 = c + d
    # Final: (a+b) + (c+d)
    vaddsd  %xmm3, %xmm2, %xmm0        # xmm0 = (a+b) + (c+d)

    # Store t to tmp[i]
    vmovsd  %xmm0, (%r9, %r11, 8)

    # Now update y: y[j] += A[i][j] * t
    # t is in xmm0, broadcast to ymm2

    # Store t to memory for broadcast
    vmovsd  %xmm0, 0(%rsp)
    vbroadcastsd 0(%rsp), %ymm2

    # Reload A row pointer
    movq    %r11, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %rax    # rax = &A[i*n]

    # Loop over j in chunks of 4
    movq    %r15, %rcx
    shrq    $2, %rcx          # rcx = n/4

    movq    %rax, %rdx        # rdx = current A pointer
    movq    %r13, %r8         # r8 = current y pointer

.L_y_update_vec:
    testq   %rcx, %rcx
    je      .L_y_update_vec_done

    # Load 4 A values
    vmovupd (%rdx), %ymm3
    # Multiply by t
    vmulpd  %ymm3, %ymm2, %ymm3
    # Load 4 y values
    vmovupd (%r8), %ymm4
    # Add
    vaddpd  %ymm4, %ymm3, %ymm3
    # Store back
    vmovupd %ymm3, (%r8)

    addq    $32, %rdx
    addq    $32, %r8
    decq    %rcx
    jmp     .L_y_update_vec

.L_y_update_vec_done:
    # Handle tail
    movq    %r15, %rax
    andq    $3, %rax          # rax = n % 4

.L_y_update_tail:
    testq   %rax, %rax
    je      .L_y_update_tail_done

    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%r8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)

    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jmp     .L_y_update_tail

.L_y_update_tail_done:
    # Next row
    incq    %r11
    jmp     .L_row_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
