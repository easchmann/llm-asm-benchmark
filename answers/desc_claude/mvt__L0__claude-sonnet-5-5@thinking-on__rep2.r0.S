    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    xorq    %r10, %r10              # i
    movq    %r9, %r11               # row pointer
.Lrow1:
    movsd   (%rsi,%r10,8), %xmm0
    xorq    %rax, %rax
.Lcol1:
    movsd   (%r11,%rax,8), %xmm1
    mulsd   (%rcx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcol1
    movsd   %xmm0, (%rsi,%r10,8)
    leaq    (%r11,%rdi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow1

    # second loop: for j, x2[i] += A[j*n+i]*y_2[j]
    leaq    -3(%rdi), %rsi          # vector limit
    xorq    %r10, %r10              # j
    movq    %r9, %r11
.Lrow2:
    vbroadcastsd (%r8,%r10,8), %ymm0
    xorq    %rax, %rax
    cmpq    %rsi, %rax
    jge     .Ltail2
.Lvec2:
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .Lvec2
.Ltail2:
    cmpq    %rdi, %rax
    jge     .Ldone2
.Lsc2:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lsc2
.Ldone2:
    leaq    (%r11,%rdi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow2
    vzeroupper
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
