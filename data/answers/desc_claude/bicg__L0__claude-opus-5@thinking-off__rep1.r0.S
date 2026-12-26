    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13

    movq    16(%rbp), %r10          // r

    testq   %rdi, %rdi
    jle     .Ldone2
    testq   %rsi, %rsi
    jle     .Ldone2

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rdi, %r11
    andq    $-4, %r11
    je      .Lzs_tail2
.Lzs_loop2:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lzs_loop2
.Lzs_tail2:
    cmpq    %rdi, %rax
    jae     .Lzs_done2
.Lzs_tl2:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzs_tl2
.Lzs_done2:

    movq    %rdi, %r11
    andq    $-4, %r11

    xorq    %r12, %r12
    movq    %rdx, %r13

.Louter2:
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10,%r12,8), %ymm3

    xorq    %rax, %rax
    cmpq    $0, %r11
    je      .Linner_tail2

.Linner_loop2:
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Linner_loop2

.Linner_tail2:
    cmpq    %rdi, %rax
    jae     .Lreduce2
.Linner_tl2:
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Linner_tl2

.Lreduce2:
    vextractf128 $1, %ymm2, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r12,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r12
    cmpq    %rsi, %r12
    jb      .Louter2

.Ldone2:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size bicg, .-bicg
