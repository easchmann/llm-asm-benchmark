    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    # zero y
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
1:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      1b

    movq    %rdx, %r11          # row pointer
    movq    %rsi, %rdx
    andq    $-4, %rdx           # vector limit
    xorq    %r10, %r10          # i
2:  # row loop
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    cmpq    %rdx, %rax
    jae     4f
3:
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      3b
4:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmpq    %rsi, %rax
    jae     6f
5:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jb      5b
6:
    vmovsd  %xmm0, (%r9,%r10,8)
    vbroadcastsd %xmm0, %ymm2

    # y[j] += A[i][j] * t
    xorq    %rax, %rax
    cmpq    %rdx, %rax
    jae     8f
7:
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      7b
8:
    cmpq    %rsi, %rax
    jae     10f
9:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      9b
10:
    leaq    (%r11,%rsi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jb      2b

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
