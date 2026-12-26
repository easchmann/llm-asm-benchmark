.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Arguments:
    #   rdi  = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi  = A (advanced to the current row)
    #   rdx  = B (advanced to the current row)
    #   rcx  = tmp (unused; reused as the row index)
    #   r8   = x
    #   r9   = y

    movq    %rdi, %r11
    andq    $-4, %r11             # r11 = n rounded down to a multiple of 4
    xorl    %ecx, %ecx            # i = 0

.p2align 4
.Lrow_loop:
    vxorpd  %ymm4, %ymm4, %ymm4   # Accumulator for A[i, :] * x
    vxorpd  %ymm5, %ymm5, %ymm5   # Accumulator for B[i, :] * x
    xorl    %r10d, %r10d          # j = 0

    testq   %r11, %r11
    je      .Lreduce

.p2align 4
.Lvector_loop:
    vmovupd (%rsi, %r10, 8), %ymm2
    vmulpd  (%r8, %r10, 8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    vmovupd (%rdx, %r10, 8), %ymm3
    vmulpd  (%r8, %r10, 8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5

    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Lvector_loop

.Lreduce:
    # Reduce the four lanes of each vector accumulator to a scalar.
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vextractf128 $1, %ymm5, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    cmpq    %rdi, %r10
    jae     .Lscale

.p2align 4
.Ltail_loop:
    vmovsd  (%rsi, %r10, 8), %xmm2
    vmulsd  (%r8, %r10, 8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  (%rdx, %r10, 8), %xmm3
    vmulsd  (%r8, %r10, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Ltail_loop

.Lscale:
    vmulsd  %xmm0, %xmm4, %xmm4   # alpha * dot(A[i, :], x)
    vmulsd  %xmm1, %xmm5, %xmm5   # beta  * dot(B[i, :], x)
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9, %rcx, 8)

    leaq    (%rsi, %rdi, 8), %rsi # Advance A by one row
    leaq    (%rdx, %rdi, 8), %rdx # Advance B by one row
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lrow_loop

    vzeroupper
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits
