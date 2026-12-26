.text
.globl gesummv
.type gesummv, @function
gesummv:
    # n = rdi, alpha = xmm0, beta = xmm1
    # A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
    movq    %rdi, %r10              # rows remaining

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # A dot product, accumulator 0
    vxorpd  %ymm3, %ymm3, %ymm3     # B dot product, accumulator 0
    vxorpd  %ymm4, %ymm4, %ymm4     # A dot product, accumulator 1
    vxorpd  %ymm5, %ymm5, %ymm5     # B dot product, accumulator 1

    movq    %rdi, %rax              # columns remaining
    movq    %r8, %r11               # current x pointer

.Leight_columns:
    cmpq    $8, %rax
    jb      .Lfour_columns_test

    vmovupd (%r11), %ymm6
    vmulpd  (%rsi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  (%rdx), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd 32(%r11), %ymm6
    vmulpd  32(%rsi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $64, %rsi
    addq    $64, %rdx
    addq    $64, %r11
    subq    $8, %rax
    jmp     .Leight_columns

.Lfour_columns_test:
    cmpq    $4, %rax
    jb      .Lreduce

    vmovupd (%r11), %ymm6
    vmulpd  (%rsi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  (%rdx), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %r11
    subq    $4, %rax

.Lreduce:
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    testq   %rax, %rax
    jz      .Lfinish_row

.Lscalar_tail:
    vmovsd  (%r11), %xmm6
    vmulsd  (%rsi), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r11
    subq    $1, %rax
    jne     .Lscalar_tail

.Lfinish_row:
    vmovsd  %xmm2, (%rcx)           # tmp[i] = dot(A[i], x)
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * dot(B[i], x)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    addq    $8, %rcx
    addq    $8, %r9
    decq    %r10
    jne     .Lrow_loop

    vzeroupper
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits
