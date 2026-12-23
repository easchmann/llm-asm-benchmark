.globl gesummv
gesummv:
    # Save callee-saved registers if used (none used here)
    
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Compute 8*n for row stride in bytes
    movq %rdi, %r10          # r10 = n
    shlq $3, %r10            # r10 = n * 8

    # Number of vectorized columns: n & ~3
    movq %rdi, %rax
    andq $-4, %rax           # rax = (n / 4) * 4

    # Outer loop over rows
    xorl %r11d, %r11d        # i = 0
.Lrow_loop:
    cmpq %rdi, %r11
    jae .Ldone

    # Zero accumulators for A and B
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Vector part: j = 0 to rax, step 4
    xorl %r12d, %r12d        # j = 0
.Lvector_loop:
    cmpq %rax, %r12
    jae .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8,%r12,8), %ymm4

    # A[i][j..j+3] * x
    vmovupd (%rsi,%r12,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # B[i][j..j+3] * x
    vmovupd (%rdx,%r12,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r12
    jmp .Lvector_loop

.Lvector_done:
    # Horizontal add for ymm2 (A) and ymm3 (B)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2   # xmm2 = A_scalar

    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3   # xmm3 = B_scalar

    # Scalar tail: process remaining columns
.Lscalar_loop:
    cmpq %rdi, %r12
    jae .Lscalar_done

    movq %r12, %r13
    shlq $3, %r13            # offset = 8*j
    movsd (%r8,%r13), %xmm4   # x[j]

    # A[i][j] * x[j]
    movsd (%rsi,%r13), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2

    # B[i][j] * x[j]
    movsd (%rdx,%r13), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3

    incq %r12
    jmp .Lscalar_loop

.Lscalar_done:
    # Write tmp[i] = A_scalar
    movq %r11, %r13
    shlq $3, %r13            # offset = 8*i
    movsd %xmm2, (%rcx,%r13)

    # y[i] = alpha * A_scalar + beta * B_scalar
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%r13)

    # Advance row pointers for A and B by stride 8*n
    addq %r10, %rsi
    addq %r10, %rdx

    incq %r11
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
