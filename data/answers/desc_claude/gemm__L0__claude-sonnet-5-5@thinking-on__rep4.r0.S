    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    movq    %r9, %rbx              # B base
    movq    %rsi, %r12
    shlq    $3, %r12               # row stride of B/C in bytes
    vbroadcastsd %xmm0, %ymm0      # alpha
    vbroadcastsd %xmm1, %ymm1      # beta
.Li:
    # scale row of C by beta
    xorl    %eax, %eax
.Ls4:
    leaq    4(%rax), %r10
    cmpq    %rsi, %r10
    jg      .Ls1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    movq    %r10, %rax
    jmp     .Ls4
.Ls1:
    cmpq    %rsi, %rax
    jge     .Lsd
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ls1
.Lsd:
    movq    %rdx, %r11             # k counter
    movq    %rbx, %r9              # B row pointer
.Lk:
    vmulsd  (%r8), %xmm0, %xmm2    # alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2
    addq    $8, %r8
    xorl    %eax, %eax
.Lj4:
    leaq    4(%rax), %r10
    cmpq    %rsi, %r10
    jg      .Lj1
    vmulpd  (%r9,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    movq    %r10, %rax
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %rax
    jge     .Ljd
    vmulsd  (%r9,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj1
.Ljd:
    addq    %r12, %r9
    decq    %r11
    jnz     .Lk
    addq    %r12, %rcx
    decq    %rdi
    jnz     .Li
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
