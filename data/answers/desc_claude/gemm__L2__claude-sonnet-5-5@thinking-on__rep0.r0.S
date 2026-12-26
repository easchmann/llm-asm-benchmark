    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx              # nj rounded down to multiple of 4
    vbroadcastsd %xmm0, %ymm0      # alpha
    vbroadcastsd %xmm1, %ymm2      # beta
.Lrow:
    # scale row of C by beta
    xorl    %eax, %eax
.Lsv:
    cmpq    %rbx, %rax
    jge     .Lst
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lsv
.Lst:
    cmpq    %rsi, %rax
    jge     .Lsd
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lst
.Lsd:
    movq    %rdx, %r10             # k counter
    movq    %r9, %r11              # B row pointer
.Lk:
    vbroadcastsd (%r8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3    # alpha*A[i][k]
    xorl    %eax, %eax
.Ljv:
    cmpq    %rbx, %rax
    jge     .Ljt
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Ljv
.Ljt:
    cmpq    %rsi, %rax
    jge     .Ljd
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Ljd:
    addq    $8, %r8
    leaq    (%r11,%rsi,8), %r11
    decq    %r10
    jnz     .Lk
    leaq    (%rcx,%rsi,8), %rcx
    decq    %rdi
    jnz     .Lrow
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
