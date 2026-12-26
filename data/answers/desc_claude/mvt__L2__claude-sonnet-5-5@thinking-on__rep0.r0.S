    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    movq    %r9, %r11
    movq    %rdi, %r10
1:  # x1[i] += sum_j A[i][j]*y_1[j]
    movsd   (%rsi), %xmm0
    xorl    %eax, %eax
2:
    movsd   (%r11,%rax,8), %xmm1
    mulsd   (%rcx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jne     2b
    movsd   %xmm0, (%rsi)
    addq    $8, %rsi
    leaq    (%r11,%rdi,8), %r11
    decq    %r10
    jnz     1b

    # x2[j] += A[i][j]*y_2[i]
    movq    %r9, %r11
    movq    %rdi, %r10
    leaq    -3(%rdi), %rcx
3:
    vbroadcastsd (%r8), %ymm2
    xorl    %eax, %eax
    cmpq    %rcx, %rax
    jge     5f
4:
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      4b
5:
    cmpq    %rdi, %rax
    jge     7f
6:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      6b
7:
    addq    $8, %r8
    leaq    (%r11,%rdi,8), %r11
    decq    %r10
    jnz     3b
    vzeroupper
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
