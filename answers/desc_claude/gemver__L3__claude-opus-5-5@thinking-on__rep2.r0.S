    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # w
    movq    64(%rsp), %r11          # x
    movq    72(%rsp), %r12          # y
    movq    80(%rsp), %r13          # z

    vmovapd %xmm0, %xmm14           # alpha
    vmovapd %xmm1, %xmm15           # beta

    leaq    (,%rdi,8), %rax         # row stride in bytes
    movq    %rdi, %rbp
    andq    $-4, %rbp               # vectorizable length

    # Phase 1+2: update row i of A, then x += (beta*y[i]) * A[i][:]
    movq    %rsi, %r15
    xorl    %ebx, %ebx
.Li:
    vbroadcastsd (%rdx,%rbx,8), %ymm0
    vbroadcastsd (%r8,%rbx,8), %ymm1
    vmulsd  (%r12,%rbx,8), %xmm15, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %r14d, %r14d
.Lj4:
    cmpq    %rbp, %r14
    jge     .Ljt
    vmovupd (%rcx,%r14,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%r15,%r14,8), %ymm3, %ymm3
    vmovupd (%r9,%r14,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r11,%r14,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .Lj4
.Ljt:
    cmpq    %rdi, %r14
    jge     .Ljd
    vmovsd  (%rcx,%r14,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r15,%r14,8), %xmm3, %xmm3
    vmovsd  (%r9,%r14,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r11,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%r14,8)
    incq    %r14
    jmp     .Ljt
.Ljd:
    addq    %rax, %r15
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Li

    # x += z
    xorl    %ebx, %ebx
.Lz:
    vmovsd  (%r11,%rbx,8), %xmm3
    vaddsd  (%r13,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rbx,8)
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lz

    # Phase 3: w[i] += alpha * dot(A[i], x)
    movq    %rsi, %r15
    xorl    %ebx, %ebx
.Lk:
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %r14d, %r14d
.Lk4:
    cmpq    %rbp, %r14
    jge     .Lkh
    vmovupd (%r15,%r14,8), %ymm4
    vmulpd  (%r11,%r14,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %r14
    jmp     .Lk4
.Lkh:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
.Lkt:
    cmpq    %rdi, %r14
    jge     .Lkd
    vmovsd  (%r15,%r14,8), %xmm4
    vmulsd  (%r11,%r14,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %r14
    jmp     .Lkt
.Lkd:
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  (%r10,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rbx,8)
    addq    %rax, %r15
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lk

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
