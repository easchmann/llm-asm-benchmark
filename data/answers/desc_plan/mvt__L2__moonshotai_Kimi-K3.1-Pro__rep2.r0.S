.text
.globl mvt
.type mvt, @function
mvt:
    pushq   %r12
    pushq   %r13

    # r10 = n rounded down to a multiple of four
    movq    %rdi, %r10
    andq    $-4, %r10

    # r11 = matrix row stride in bytes; rax = current row of A
    movq    %rdi, %r11
    shlq    $3, %r11
    movq    %r9, %rax

    xorl    %r12d, %r12d          # i = 0

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0   # dot-product accumulator
    vbroadcastsd (%r8,%r12,8), %ymm3  # t = y_2[i]
    xorl    %r13d, %r13d          # j = 0

    cmpq    %r10, %r13
    jae     .Lreduce

.Lvector_loop:
    vmovupd (%rax,%r13,8), %ymm1  # A[i,j..j+3]
    vmovupd (%rcx,%r13,8), %ymm2  # y_1[j..j+3]

    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm3, %ymm1, %ymm1   # A[i,j..j+3] * t
    vmovupd (%rdx,%r13,8), %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r13,8)

    addq    $4, %r13
    cmpq    %r10, %r13
    jb      .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rdi, %r13
    jae     .Lstore_x1

.Lscalar_tail:
    vmovsd  (%rax,%r13,8), %xmm1  # A[i,j]

    vmulsd  (%rcx,%r13,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rdx,%r13,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r13,8)

    incq    %r13
    cmpq    %rdi, %r13
    jb      .Lscalar_tail

.Lstore_x1:
    vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)

    addq    %r11, %rax
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lrow_loop

    vzeroupper
    popq    %r13
    popq    %r12
    ret

.size mvt, .-mvt
.section .note.GNU-stack,"",@progbits
