    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    # xmm0=alpha, xmm1=beta
    vzeroupper

    # Keep n and pointers in callee-saved not needed; all caller-saved.
    # We'll use:
    #   r10 = i (row index)
    #   r11 = j (column index)
    #   rax = n & -4  (number of columns in vector part)
    #   rsi = current A row pointer
    #   rdx = current B row pointer
    #   rcx = tmp pointer
    #   r9  = y pointer

    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n - (n % 4), vector count

    xorq    %r10, %r10         # i = 0

    # Precompute row stride in bytes: 8*n
    leaq    (%rdi,%rdi,8), %r12    # r12 = 9*n (wrong; fix below)
    # Actually compute 8*n into r13
    movq    %rdi, %r13
    shlq    $3, %r13            # r13 = 8*n

    # Save these because we'll recompute? Let's just use r13 for stride.

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # Clear accumulators
    vxorpd  %ymm2, %ymm2, %ymm2    # A sum
    vxorpd  %ymm3, %ymm3, %ymm3    # B sum

    # Vector part
    xorq    %r11, %r11         # j = 0
    cmpq    %rax, %r11
    jge     .Lvector_done

.Lvector_loop:
    vmovupd (%r8,%r11,8), %ymm4      # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5      # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5      # B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lvector_done:
    # Reduce ymm2 (A sum) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # Reduce ymm3 (B sum) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # Scalar tail
    cmpq    %rdi, %r11
    jge     .Ltail_done

.Ltail_loop:
    vmovsd  (%r8,%r11,8), %xmm4    # x[j]
    vmovsd  (%rsi,%r11,8), %xmm5    # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%r11,8), %xmm5    # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    cmpq    %rdi, %r11
    jl      .Ltail_loop

.Ltail_done:
    # tmp[i] = A_sum
    vmovsd  %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    # Advance row pointers
    addq    %r13, %rsi
    addq    %r13, %rdx
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
