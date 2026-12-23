    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Compute aligned vector count: rax = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax

    # Save original n for later (needed for row stride)
    pushq   %rdi

    # Compute byte stride for row advancement: 8 * n
    shlq    $3, %rdi                # rdi = 8 * n
    movq    %rdi, %r11              # r11 = 8 * n (row stride in bytes)

    # Restore n to rdi
    popq    %rdi

    # Initialize row index i = 0
    xorq    %r10, %r10              # r10 = i

.Lrow_loop:
    # Check if i < n
    cmpq    %rdi, %r10
    jge     .Ldone

    # Zero accumulators
    vxorpd  %ymm2, %ymm2, %ymm2    # A-sum
    vxorpd  %ymm3, %ymm3, %ymm3    # B-sum

    # Vector loop for j from 0 to rax step 4
    xorq    %r11, %r11              # j = 0

    cmpq    %rax, %r11
    jge     .Lscalar_loop

.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    
    # A[i][j..j+3] * x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5     # A * x
    vaddpd  %ymm5, %ymm2, %ymm2     # accumulate A

    # B[i][j..j+3] * x[j..j+3]
    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5     # B * x
    vaddpd  %ymm5, %ymm3, %ymm3     # accumulate B

    # Advance j
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lscalar_loop:
    # Scalar loop for remaining columns: j < n
    cmpq    %rdi, %r11
    jge     .Lreduce

    # Scalar A and B computations
    movsd   (%r8,%r11,8), %xmm4     # x[j]
    movsd   (%rsi,%r11,8), %xmm5    # A[i][j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2            # tmp += A*x

    movsd   (%rdx,%r11,8), %xmm5    # B[i][j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3            # y_sum += B*x

    incq    %r11
    jmp     .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (A-sum) horizontally to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2

    # Reduce ymm3 (B-sum) horizontally to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    # Store tmp[i] = A-sum
    movsd   %xmm2, (%rcx,%r10,8)

    # Compute y[i] = alpha * A-sum + beta * B-sum
    vmovsd  %xmm0, %xmm4, %xmm4     # alpha
    vmulsd  %xmm2, %xmm4, %xmm4     # alpha * A-sum
    vmovsd  %xmm1, %xmm5, %xmm5     # beta
    vmulsd  %xmm3, %xmm5, %xmm5     # beta * B-sum
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9,%r10,8)     # y[i]

    # Advance row pointers: A += 8*n, B += 8*n
    movq    %rdi, %r11              # r11 = n (original)
    shlq    $3, %r11                # r11 = 8*n
    addq    %r11, %rsi
    addq    %r11, %rdx

    # Advance i
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
