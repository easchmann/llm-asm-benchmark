    .text
    .globl gesummv
    .type gesummv, @function
    .p2align 4

gesummv:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters
    movq    %rdi, %r12          # r12 = n
    movapd  %xmm0, %xmm6        # xmm6 = alpha
    movapd  %xmm1, %xmm7        # xmm7 = beta
    movq    %rsi, %r13          # r13 = A
    movq    %rdx, %r14          # r14 = B
    movq    %rcx, %r15          # r15 = tmp
    # r8 = x, r9 = y (caller-saved, safe to use as locals)

    xorl    %r10d, %r10d        # r10 = row index i = 0

.Louter:
    # Compute byte offset for row i: i * n * 8
    movq    %r12, %rax
    imulq   %r10, %rax
    shlq    $3, %rax

    leaq    (%r13, %rax), %rcx  # rcx = &A[i*n]
    leaq    (%r14, %rax), %rdx  # rdx = &B[i*n]

    # Initialize YMM accumulators
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = dot_A (4 lanes)
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = dot_B (4 lanes)

    # Set up inner-loop pointers
    movq    %rcx, %rsi            # rsi = A row pointer
    movq    %r8,  %r11            # r11 = x pointer
    # rdx = B row pointer

    # Main vectorized loop: n/4 iterations
    movq    %r12, %rax
    shrq    $2, %rax              # rax = n/4

.Linner:
    vmovupd (%rsi), %ymm2         # ymm2 = A[i][j..j+3]
    vmovupd (%r11), %ymm3         # ymm3 = x[j..j+3]
    vmovupd (%rdx), %ymm4         # ymm4 = B[i][j..j+3]

    # dot_A += A_chunk * x_chunk
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # dot_B += B_chunk * x_chunk
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $32, %rsi
    addq    $32, %r11
    addq    $32, %rdx

    decq    %rax
    jnz     .Linner

    # Scalar remainder (n % 4 elements)
    movq    %r12, %rax
    andq    $3, %rax              # rax = n % 4
    jz      .Lno_rem

    vxorpd  %xmm4, %xmm4, %xmm4   # rem_A = 0 (scalar, lane 0)
    vxorpd  %xmm5, %xmm5, %xmm5   # rem_B = 0 (scalar, lane 0)

.Lrem_iter:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  (%rdx), %xmm3
    vmulsd  (%r11), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    addq    $8, %rsi
    addq    $8, %r11
    addq    $8, %rdx

    decq    %rax
    jnz     .Lrem_iter

.Lno_rem:
    # Horizontal sum of ymm0 -> scalar dot_A in xmm0[0]
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = upper [c, d]
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = lower [a, b]
    addpd   %xmm2, %xmm0            # xmm0 = [a+c, b+d]
    movhlps %xmm0, %xmm2            # xmm2[0] = b+d
    addsd   %xmm2, %xmm0            # xmm0[0] = a+b+c+d
    vaddsd  %xmm4, %xmm0, %xmm0     # add scalar remainder -> full dot_A

    # Horizontal sum of ymm1 -> scalar dot_B in xmm1[0]
    vextractf128 $1, %ymm1, %xmm3   # xmm3 = upper [c, d]
    vextractf128 $0, %ymm1, %xmm1   # xmm1 = lower [a, b]
    addpd   %xmm3, %xmm1            # xmm1 = [a+c, b+d]
    movhlps %xmm1, %xmm3            # xmm3[0] = b+d
    addsd   %xmm3, %xmm1            # xmm1[0] = a+b+c+d
    vaddsd  %xmm5, %xmm1, %xmm1     # add scalar remainder -> full dot_B

    # Store tmp[i] = dot_A
    movq    %r10, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%r15, %rax)

    # y[i] = alpha * dot_A + beta * dot_B
    vmulsd  %xmm6, %xmm0, %xmm2     # xmm2[0] = alpha * dot_A
    vmulsd  %xmm7, %xmm1, %xmm3     # xmm3[0] = beta * dot_B
    vaddsd  %xmm3, %xmm2, %xmm2     # xmm2[0] = alpha*dot_A + beta*dot_B

    # Store y[i]
    movq    %r10, %rax
    shlq    $3, %rax
    movsd   %xmm2, (%r9, %rax)

    # Advance to next row
    incq    %r10
    cmpq    %r12, %r10
    jl      .Louter

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gesummv, .-gesummv
