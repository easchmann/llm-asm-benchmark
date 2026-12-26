    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save alpha and beta in xmm6 and xmm7
    vmovapd %xmm0, %xmm6          # save alpha
    vmovapd %xmm1, %xmm7          # save beta

    # rax = n & -4   (count of full 4-element vector iterations)
    movq    %rdi, %rax
    andq    $-4, %rax             # rax = n - (n % 4)

    # r10 = row index
    xorl    %r10d, %r10d

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # zero accumulators
    vxorpd  %ymm2, %ymm2, %ymm2   # A accumulator
    vxorpd  %ymm3, %ymm3, %ymm3   # B accumulator

    # scalar j index
    xorl    %r11d, %r11d

    # vector part: j = 0 .. rax-1
    cmpq    %rax, %r11
    jge     .Lvector_done

.Lvector_loop:
    vmovupd (%r8, %r11, 8), %ymm4       # x[j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm5       # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx, %r11, 8), %ymm5       # B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lvector_done:
    # reduce ymm2 (A_sum)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovapd %xmm2, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4      # xmm4 = scalar A_sum

    # reduce ymm3 (B_sum)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vmovapd %xmm3, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5      # xmm5 = scalar B_sum

    # scalar tail: handle remaining columns
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

    movsd   (%r8, %r11, 8), %xmm0   # x[j]
    movsd   (%rsi, %r11, 8), %xmm1  # A[i][j]
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm4            # A_sum += A[i][j]*x[j]

    movsd   (%rdx, %r11, 8), %xmm1  # B[i][j]
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm5            # B_sum += B[i][j]*x[j]

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # tmp[i] = A_sum
    movsd   %xmm4, (%rcx, %r10, 8)

    # y[i] = alpha * A_sum + beta * B_sum
    # alpha is in xmm6, beta in xmm7
    vmovsd  %xmm6, %xmm1, %xmm1     # beta
    vmovsd  %xmm7, %xmm0, %xmm0     # alpha
    vmulsd  %xmm0, %xmm4, %xmm0
    vmulsd  %xmm1, %xmm5, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r9, %r10, 8)

    # advance pointers
    leaq    (%rsi, %rdi, 8), %rsi
    leaq    (%rdx, %rdi, 8), %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
