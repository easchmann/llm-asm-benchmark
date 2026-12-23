    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbx

    # rbx = largest multiple of 4 not exceeding n.
    movq    %rdi, %rbx
    andq    $-4, %rbx

    movq    %r9, %rax              # rax = current row of A
    xorl    %r10d, %r10d           # i = 0

    # Each iteration computes x1[i] and also applies row i of A to x2:
    #     x2[k] += A[i*n+k] * y_2[i],  k = 0 .. n-1
    # This is equivalent to the second loop because rows are visited in
    # increasing i order.
    .p2align 4
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # four-lane x1 dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3 # y_2[i]
    xorl    %r11d, %r11d            # j = 0

    cmpq    %rbx, %r11
    jge     .Lreduce_dot

    .p2align 4
.Lvector_loop:
    vmovupd (%rax,%r11,8), %ymm1    # A[i][j .. j+3]

    vmulpd  (%rcx,%r11,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # x1 dot-product contribution

    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)    # update four x2 elements

    addq    $4, %r11
    cmpq    %rbx, %r11
    jl      .Lvector_loop

.Lreduce_dot:
    # Horizontally sum the four lanes of ymm0 into the low lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rdi, %r11
    jge     .Lrow_done

    .p2align 4
.Lscalar_tail:
    vmovsd  (%rax,%r11,8), %xmm1    # A[i][j]

    vmulsd  (%rcx,%r11,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm1, %xmm1     # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lscalar_tail

.Lrow_done:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    incq    %r10
    # At this point j == n, so advance rax by n doubles.
    leaq    (%rax,%r11,8), %rax
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
