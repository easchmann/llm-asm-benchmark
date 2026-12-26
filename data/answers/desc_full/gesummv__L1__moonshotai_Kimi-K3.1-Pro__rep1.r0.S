    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %r10              # Number of rows remaining
    movq    %rdi, %r11
    shlq    $3, %r11                # Bytes per matrix row

    andq    $-4, %rdi
    shlq    $3, %rdi                # Byte offset of the scalar tail

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # Four partial sums for A*x
    vxorpd  %ymm3, %ymm3, %ymm3     # Four partial sums for B*x
    xorl    %eax, %eax              # Byte offset within the rows

.Lvector_loop:
    cmpq    %rdi, %rax
    jae     .Lreduce

    vmovupd (%r8,%rax), %ymm4       # x[j..j+3]
    vmovupd (%rsi,%rax), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5     # A[i][j..j+3] * x[j..j+3]

    vmovupd (%rdx,%rax), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6     # B[i][j..j+3] * x[j..j+3]

    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $32, %rax
    jmp     .Lvector_loop

.Lreduce:
    # Reduce each set of four partial sums to a scalar in the low lane.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Ltail_loop:
    cmpq    %r11, %rax
    jae     .Lrow_finished

    vmovsd  (%r8,%rax), %xmm4
    vmulsd  (%rsi,%rax), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmulsd  (%rdx,%rax), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    addq    $8, %rax
    jmp     .Ltail_loop

.Lrow_finished:
    vmovsd  %xmm2, (%rcx)           # tmp[i] = sum(A[i][:] * x[:])

    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * sum(B[i][:] * x[:])
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    addq    %r11, %rsi              # Advance to the next A and B rows
    addq    %r11, %rdx
    addq    $8, %rcx
    addq    $8, %r9

    decq    %r10
    jne     .Lrow_loop

    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
