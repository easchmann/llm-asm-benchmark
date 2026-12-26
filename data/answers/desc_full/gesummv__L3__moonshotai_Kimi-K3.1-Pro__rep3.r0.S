.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments:
    #   rdi = n, xmm0 = alpha, xmm1 = beta
    #   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    # Preserve alpha and beta while xmm0/xmm1 are used as accumulators.
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    # r11 = largest multiple of 4 not exceeding n.
    movq    %rdi, %r11
    andq    $-4, %r11

    # tmp is not needed; use rcx for the row stride in bytes.
    leaq    0(,%rdi,8), %rcx

    xorl    %r10d, %r10d             # row index i

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0      # four partial sums for A*x
    vxorpd  %ymm1, %ymm1, %ymm1      # four partial sums for B*x
    xorl    %eax, %eax               # column index j

.Lvector_loop:
    cmpq    %r11, %rax
    jae     .Lreduce

    vmovupd (%r8,%rax,8), %ymm2

    vmovupd (%rsi,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce:
    # Add the high and low 128-bit halves of each accumulator.
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1

    # Horizontally add the remaining two doubles in each accumulator.
    vpermilpd $1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

.Lscalar_tail:
    cmpq    %rdi, %rax
    jae     .Lstore

    vmovsd  (%r8,%rax,8), %xmm2

    vmovsd  (%rsi,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    incq    %rax
    jmp     .Lscalar_tail

.Lstore:
    # y[i] = alpha * (A row dot x) + beta * (B row dot x)
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    %rcx, %rsi               # next row of A
    addq    %rcx, %rdx               # next row of B
    addq    $8, %r9                  # next element of y
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits
