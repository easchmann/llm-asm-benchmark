.text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    xorq    %r10, %r10            # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax             # rax = n & -4 (vector loop limit)

.row_loop:
    cmpq    %r10, %rdi
    jge     .done

    vxorpd  %ymm2, %ymm2, %ymm2    # sumA = 0
    vxorpd  %ymm3, %ymm3, %ymm3    # sumB = 0

    xorq    %r11, %r11            # j = 0

    testq   %rax, %rax
    jz      .scalar_loop

.vec_loop:
    cmpq    %r11, %rax
    jge     .vec_done

    vmovupd (%r8, %r11, 8), %ymm4      # load x[j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm5     # load A[i][j..j+3]
    vmovupd (%rdx, %r11, 8), %ymm6     # load B[i][j..j+3]

    vmulpd  %ymm4, %ymm5, %ymm5        # A * x
    vmulpd  %ymm4, %ymm6, %ymm6        # B * x

    vaddpd  %ymm5, %ymm2, %ymm2        # sumA +=
    vaddpd  %ymm6, %ymm3, %ymm3        # sumB +=

    addq    $4, %r11
    jmp     .vec_loop

.vec_done:
    # Reduce ymm2 (sumA) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4      # xmm4 = upper 2 elements
    vaddpd       %xmm4, %xmm2, %xmm2   # xmm2 = lower2 + upper2
    # Now xmm2 has [a0+a2, a1+a3]
    vmovhlps     %xmm2, %xmm2, %xmm4   # xmm4 = high 64 bits of xmm2 (a1+a3)
    vaddsd       %xmm4, %xmm2, %xmm2   # xmm2 = (a0+a2) + (a1+a3)

    # Reduce ymm3 (sumB) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm4, %xmm3, %xmm3
    vmovhlps     %xmm3, %xmm3, %xmm4
    vaddsd       %xmm4, %xmm3, %xmm3

.scalar_loop:
    cmpq    %r11, %rdi
    jge     .scalar_done

    vmovsd  (%r8, %r11, 8), %xmm4      # x[j]
    vmovsd  (%rsi, %r11, 8), %xmm5     # A[i][j]
    vmovsd  (%rdx, %r11, 8), %xmm6     # B[i][j]

    vmulsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm4, %xmm6, %xmm6

    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm3, %xmm3

    incq    %r11
    jmp     .scalar_loop

.scalar_done:
    vmovsd  %xmm2, (%rcx, %r10, 8)     # tmp[i] = sumA

    vmulsd  %xmm0, %xmm2, %xmm4        # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm5        # beta  * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9, %r10, 8)      # y[i] = alpha*sumA + beta*sumB

    incq    %r10
    leaq    (%rsi, %rdi, 8), %rsi      # advance A to next row
    leaq    (%rdx, %rdi, 8), %rdx      # advance B to next row

    jmp     .row_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
