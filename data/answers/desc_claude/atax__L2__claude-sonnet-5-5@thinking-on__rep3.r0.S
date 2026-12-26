    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
1:  cmpq    %rsi, %rax
    jge     2f
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     1b
2:
    xorq    %r10, %r10              # i
    movq    %rdx, %r11              # row pointer
3:  cmpq    %rdi, %r10
    jge     9f
    # dot product
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    leaq    -4(%rsi), %rdx          # n-4
4:  cmpq    %rdx, %rax
    jg      5f
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     4b
5:  vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
6:  cmpq    %rsi, %rax
    jge     7f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     6b
7:  vmovsd  %xmm0, (%r9,%r10,8)
    # y += row * tmp[i]
    vbroadcastsd %xmm0, %ymm2
    xorq    %rax, %rax
8:  cmpq    %rdx, %rax
    jg      10f
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     8b
10: cmpq    %rsi, %rax
    jge     11f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     10b
11: leaq    (%r11,%rsi,8), %r11
    incq    %r10
    jmp     3b
9:  vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
