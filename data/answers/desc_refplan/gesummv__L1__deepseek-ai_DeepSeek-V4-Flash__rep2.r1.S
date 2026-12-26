    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    # xmm0=alpha, xmm1=beta

    vzeroupper

    # Compute n & -4 (vector count) into rax
    movq    %rdi, %rax
    andq    $-4, %rax

    # Row index i in r10, column index j in r11
    xorq    %r10, %r10

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # Clear accumulators
    vxorpd  %ymm2, %ymm2, %ymm2    # A sum
    vxorpd  %ymm3, %ymm3, %ymm3    # B sum

    # Vector part
    xorq    %r11, %r11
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

    # Advance row pointers: A += 8*n, B += 8*n
    # Compute 8*n into a caller-saved register we can clobber. 
    # We have rax (vector count) no longer needed here. 
    # Save n in rdi; we can use r11 as temp.
    movq    %rdi, %r11
    shlq    $3, %r11        # r11 = 8*n
    addq    %r11, %rsi
    addq    %r11, %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
