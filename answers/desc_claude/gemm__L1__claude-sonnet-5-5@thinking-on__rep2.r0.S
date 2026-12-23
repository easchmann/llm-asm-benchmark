    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    vbroadcastsd %xmm1, %ymm3        # beta
    movq    %rsi, %r11
    shlq    $3, %r11                 # row bytes
.Li_loop:
    testq   %rdi, %rdi
    jz      .Ldone
    # scale row of C by beta
    xorq    %rax, %rax
.Ls4:
    leaq    4(%rax), %r10
    cmpq    %rsi, %r10
    ja      .Lst
    vmovupd (%rcx,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    movq    %r10, %rax
    jmp     .Ls4
.Lst:
    cmpq    %rsi, %rax
    jae     .Lsend
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lst
.Lsend:
    movq    %r9, %r12                # B row pointer
    movq    %rdx, %rbx               # k counter
.Lk_loop:
    vmovsd  (%r8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4      # t = alpha*A[i][k]
    vbroadcastsd %xmm4, %ymm5
    xorq    %rax, %rax
.Lj4:
    leaq    4(%rax), %r10
    cmpq    %rsi, %r10
    ja      .Ljt
    vmovupd (%r12,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)
    movq    %r10, %rax
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %rax
    jae     .Ljend
    vmulsd  (%r12,%rax,8), %xmm5, %xmm6
    vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Ljend:
    addq    $8, %r8
    addq    %r11, %r12
    decq    %rbx
    jnz     .Lk_loop
    addq    %r11, %rcx
    decq    %rdi
    jmp     .Li_loop
.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
