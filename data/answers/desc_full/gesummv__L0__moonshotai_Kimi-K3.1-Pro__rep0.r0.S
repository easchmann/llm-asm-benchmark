    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    # Arguments:
    #   rdi   = n
    #   xmm0  = alpha
    #   xmm1  = beta
    #   rsi   = A
    #   rdx   = B
    #   rcx   = tmp
    #   r8    = x
    #   r9    = y

    movq    %rdi, %r10              # Number of rows remaining
    movq    %rdi, %r11
    andq    $-4, %r11               # n rounded down to a multiple of 4

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # Four partial sums for tmp[i]
    vxorpd  %ymm3, %ymm3, %ymm3     # Four partial sums for y[i]
    xorl    %eax, %eax              # j = 0

    cmpq    %r11, %rax
    jge     .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%r8,%rax,8), %ymm4
    vmovapd %ymm4, %ymm5
    vmulpd  (%rsi,%rax,8), %ymm4, %ymm4
    vmulpd  (%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lvector_loop

.Lreduce:
    # Horizontally reduce the tmp accumulator into xmm2[0].
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Horizontally reduce the y accumulator into xmm3[0].
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    cmpq    %rdi, %rax
    jge     .Lrow_done

    .p2align 4
.Ltail_loop:
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%rsi,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_loop

.Lrow_done:
    vmovsd  %xmm2, (%rcx)            # tmp[i] = dot(A row, x)
    vmulsd  %xmm0, %xmm2, %xmm2      # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3      # beta * dot(B row, x)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    leaq    (%rsi,%rdi,8), %rsi      # Advance to the next matrix rows
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %rcx
    addq    $8, %r9

    decq    %r10
    jne     .Lrow_loop

    vzeroupper
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
