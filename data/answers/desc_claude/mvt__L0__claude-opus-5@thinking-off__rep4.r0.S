    .text
    .globl mvt
    .type   mvt, @function
mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10              # n
    xorq    %r11, %r11              # r = 0
    movq    %r9, %rbx               # pointer to A[r][0]
    leaq    (,%r10,8), %r12         # row stride in bytes

.Lrow:
    vbroadcastsd (%r8,%r11,8), %ymm3    # y_2[r] broadcast
    vxorpd  %ymm0, %ymm0, %ymm0         # dot accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1         # dot accumulator 1

    xorq    %rax, %rax                  # j = 0
    movq    %r10, %r13
    andq    $-8, %r13                   # n & ~7
    jmp     .Lcheck8

.Lloop8:
    vmovupd (%rbx,%rax,8), %ymm4
    vmovupd 32(%rbx,%rax,8), %ymm5

    vmulpd  (%rcx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, 32(%rdx,%rax,8)

    addq    $8, %rax
.Lcheck8:
    cmpq    %r13, %rax
    jb      .Lloop8

    vaddpd  %ymm1, %ymm0, %ymm0

    movq    %r10, %r13
    andq    $-4, %r13                   # n & ~3
    cmpq    %r13, %rax
    jae     .Lafter4

.Lloop4:
    vmovupd (%rbx,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .Lloop4

.Lafter4:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %r10, %rax
    jae     .Ltail_done

.Ltail:
    vmovsd  (%rbx,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %r10, %rax
    jb      .Ltail

.Ltail_done:
    vaddsd  (%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11,8)

    addq    %r12, %rbx
    addq    $1, %r11
    cmpq    %r10, %r11
    jb      .Lrow

    vzeroupper
.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
