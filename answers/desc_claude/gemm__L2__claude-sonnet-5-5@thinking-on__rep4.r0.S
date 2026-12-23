    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    vbroadcastsd %xmm0, %ymm0        # alpha
    vbroadcastsd %xmm1, %ymm1        # beta
    movq    %rsi, %rbx
    shlq    $3, %rbx                 # row stride in bytes of B and C
    movq    %rsi, %r12
    andq    $-4, %r12                # nj rounded down to multiple of 4
.Lrow:
    xorl    %eax, %eax
.Ls4:
    cmpq    %r12, %rax
    jae     .Lstail
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Lstail:
    cmpq    %rsi, %rax
    jae     .Lsdone
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lstail
.Lsdone:
    movq    %r9, %r10
    movq    %rdx, %r11
.Lk:
    vbroadcastsd (%r8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3      # alpha * A[i][k]
    addq    $8, %r8
    xorl    %eax, %eax
.Lj4:
    cmpq    %r12, %rax
    jae     .Ljtail
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Ljtail:
    cmpq    %rsi, %rax
    jae     .Ljdone
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljtail
.Ljdone:
    addq    %rbx, %r10
    decq    %r11
    jnz     .Lk
    addq    %rbx, %rcx
    decq    %rdi
    jnz     .Lrow
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
