    .text
    .globl gesummv
    .type gesummv,@function
gesummv:
    # Arguments (System V AMD64):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r10, %r10        # i = 0

.Lrow_loop:
    # inner sum accumulators
    xorpd   %xmm2, %xmm2      # sumA (tmp[i])
    xorpd   %xmm3, %xmm3      # sumB (y[i])

    xorq    %r11, %r11        # j = 0

    # compute row base offset = i*n*8 for A and B
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r12   # A row pointer
    leaq    (%rdx,%rax,8), %r13   # B row pointer

    movq    %rdi, %r14        # n copy for loop bound
    cmpq    $4, %r14
    jl      .Lscalar_loop

    # vectorized loop, 4 doubles at a time using AVX
    vxorpd  %ymm4, %ymm4, %ymm4   # sumA vec
    vxorpd  %ymm5, %ymm5, %ymm5   # sumB vec

    movq    %r14, %rax
    andq    $-4, %rax         # rax = n & ~3 (multiple of 4)
    xorq    %r11, %r11

.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done

    vmovupd (%r12,%r11,8), %ymm6   # A[i][j..j+3]
    vmovupd (%r13,%r11,8), %ymm7   # B[i][j..j+3]
    vmovupd (%r8,%r11,8), %ymm8    # x[j..j+3]

    vmulpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm4 -> xmm2, ymm5 -> xmm3
    vextractf128 $1, %ymm4, %xmm9
    vaddpd  %xmm9, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovapd %xmm4, %xmm2

    vextractf128 $1, %ymm5, %xmm10
    vaddpd  %xmm10, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovapd %xmm5, %xmm3

    vzeroupper

.Lscalar_loop:
    cmpq    %r14, %r11
    jge     .Lrow_done

    movsd   (%r12,%r11,8), %xmm6   # A[i][j]
    movsd   (%r8,%r11,8), %xmm7    # x[j]
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%r13,%r11,8), %xmm8   # B[i][j]
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_done:
    # tmp[i] = sumA
    movsd   %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * tmp[i] + beta * sumB
    movsd   %xmm2, %xmm9
    mulsd   %xmm0, %xmm9          # alpha * tmp[i]
    movsd   %xmm3, %xmm10
    mulsd   %xmm1, %xmm10         # beta * sumB
    addsd   %xmm10, %xmm9
    movsd   %xmm9, (%r9,%r10,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size gesummv, .-gesummv
