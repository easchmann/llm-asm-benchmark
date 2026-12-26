.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %rbx                     # save callee-saved register

    # Save alpha and beta in xmm10, xmm11
    vmovsd  %xmm0, %xmm10            # alpha
    vmovsd  %xmm1, %xmm11            # beta

    # Arguments:
    # rdi = n (will move to r10)
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    movq    %rdi, %r10               # r10 = n
    xorq    %rbx, %rbx               # rbx = i (row index)
    xorq    %rax, %rax               # rax = row_offset = i * n

.Louter_loop:
    # Inner loop: compute dot products for row i
    xorq    %r11, %r11               # r11 = j (column index)
    vxorpd  %ymm4, %ymm4, %ymm4      # sumA = 0
    vxorpd  %ymm5, %ymm5, %ymm5      # sumB = 0

.Lvec_loop:
    # Check if at least 4 elements remain
    leaq    4(%r11), %rdi            # rdi = j + 4
    cmpq    %rdi, %r10
    jg      .Lvec_done

    # Load 4 elements of x, A[i][j:j+3], B[i][j:j+3]
    vmovupd (%r8,%r11,8), %ymm0      # x[j:j+3]
    vmovupd (%rsi,%rax,8,%r11,8), %ymm1  # A[row_offset + j]
    vmovupd (%rdx,%rax,8,%r11,8), %ymm2  # B[row_offset + j]

    # Multiply and accumulate
    vmulpd  %ymm0, %ymm1, %ymm3      # A * x
    vaddpd  %ymm3, %ymm4, %ymm4      # sumA += A*x
    vmulpd  %ymm0, %ymm2, %ymm3      # B * x
    vaddpd  %ymm3, %ymm5, %ymm5      # sumB += B*x

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
.Lscalar_loop:
    cmpq    %r11, %r10
    jge     .Linner_done

    # Scalar remainder
    vmovsd  (%r8,%r11,8), %xmm0      # x[j]
    vmovsd  (%rsi,%rax,8,%r11,8), %xmm1  # A[row_offset + j]
    vmovsd  (%rdx,%rax,8,%r11,8), %xmm2  # B[row_offset + j]

    vmulsd  %xmm0, %xmm1, %xmm3      # A * x
    vaddsd  %xmm3, %xmm4, %xmm4      # sumA += A*x
    vmulsd  %xmm0, %xmm2, %xmm3      # B * x
    vaddsd  %xmm3, %xmm5, %xmm5      # sumB += B*x

    incq    %r11
    jmp     .Lscalar_loop

.Linner_done:
    # Horizontal sum of ymm4 (sumA) -> xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4      # xmm4[0] = sumA

    # Horizontal sum of ymm5 (sumB) -> xmm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5      # xmm5[0] = sumB

    # Store tmp[i] = sumA
    vmovsd  %xmm4, (%rcx,%rbx,8)

    # Compute y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm10, %xmm4, %xmm4     # alpha * sumA
    vmulsd  %xmm11, %xmm5, %xmm5     # beta * sumB
    vaddsd  %xmm5, %xmm4, %xmm4      # y[i]

    # Store y[i]
    vmovsd  %xmm4, (%r9,%rbx,8)

    # Next row
    incq    %rbx
    addq    %r10, %rax               # row_offset += n
    cmpq    %rbx, %r10
    jne     .Louter_loop

    popq    %rbx
    ret
.size gesummv, .-gesummv
