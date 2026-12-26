    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # n = rdi, alpha = xmm0, beta = xmm1
    # A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
    # No stack usage needed, all registers are caller-saved.

    # rax = n & -4  (number of elements for vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = row index i = 0
    xorl    %r10d, %r10d

    # Keep original n for scalar tail and row stepping
    # We'll use r11 for j, r12 will hold 8*n for advancing row pointers
    movq    %rdi, %r12
    shlq    $3, %r12        # r12 = 8*n

.Lrow_loop:
    cmpq    %r10, %rdi
    jle     .Ldone

    # Zero accumulators ymm2 (A) and ymm3 (B)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Vector loop
    xorl    %r11d, %r11d
    cmpq    %rax, %r11
    jge     .Lvector_done

.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4
    # A row * x
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    # B row * x
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lvector_done:
    # Reduce ymm2 and ymm3 to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2   # xmm2[0] = A sum

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3   # xmm3[0] = B sum

    # Scalar tail loop
    cmpq    %r11, %rdi
    jle     .Ltail_done

.Ltail_loop:
    vmovsd  (%r8,%r11,8), %xmm4
    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    cmpq    %rdi, %r11
    jl      .Ltail_loop

.Ltail_done:
    # tmp[i] = A sum
    vmovsd  %xmm2, (%rcx,%r10,8)
    # y[i] = alpha * A_sum + beta * B_sum
    vmovsd  %xmm2, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm3, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%r10,8)

    # Advance row pointers
    addq    %r12, %rsi
    addq    %r12, %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
