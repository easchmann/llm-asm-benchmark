    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12              # original n
    movq    %rdi, %r13
    andq    $-4, %r13               # V = n rounded down to a multiple of 4
    movq    %rdi, %r14
    shlq    $3, %r14                # row stride: 8*n bytes

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector dot-product accumulator
    vbroadcastsd (%r8), %ymm1       # y_2[i] in every lane
    xorl    %r10d, %r10d            # j = 0

.Lvector_test:
    cmpq    %r13, %r10
    jae     .Lreduce

    vmovupd (%r9,%r10,8), %ymm2     # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3    # y_1[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd (%rdx,%r10,8), %ymm4    # x2[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # A[i][j..j+3] * y_2[i]
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r10,8)

    addq    $4, %r10
    jmp     .Lvector_test

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    movq    %r12, %r11
    subq    %r13, %r11              # R = n - V
    jz      .Lstore_x1

.Ltail:
    vmovsd  (%r9,%r10,8), %xmm2     # A[i][j]
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmulsd  %xmm1, %xmm2, %xmm3     # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r10,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%r10,8)

    incq    %r10
    decq    %r11
    jnz     .Ltail

.Lstore_x1:
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq    $8, %rsi                # next x1[i]
    addq    $8, %r8                 # next y_2[i]
    addq    %r14, %r9               # next row of A
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
