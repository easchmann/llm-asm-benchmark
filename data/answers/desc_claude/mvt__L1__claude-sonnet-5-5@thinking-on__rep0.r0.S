    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbx
    movq    %rdi, %rbx
    andq    $-4, %rbx            # n rounded down to a multiple of 4
    movq    %r9, %rax            # row pointer
    xorl    %r10d, %r10d         # i
.L1i:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d         # j
.L1v:
    cmpq    %rbx, %r11
    jge     .L1vend
    vmovupd (%rax,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .L1v
.L1vend:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.L1t:
    cmpq    %rdi, %r11
    jge     .L1tend
    vmovsd  (%rax,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .L1t
.L1tend:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    leaq    (%rax,%rdi,8), %rax
    incq    %r10
    cmpq    %rdi, %r10
    jl      .L1i

    # part 2: x2[i] += A[j][i] * y2[j]
    movq    %r9, %rax
    xorl    %r10d, %r10d         # j
.L2j:
    vbroadcastsd (%r8,%r10,8), %ymm0
    xorl    %r11d, %r11d         # i
.L2v:
    cmpq    %rbx, %r11
    jge     .L2t
    vmovupd (%rax,%r11,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .L2v
.L2t:
    cmpq    %rdi, %r11
    jge     .L2tend
    vmovsd  (%rax,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)
    incq    %r11
    jmp     .L2t
.L2tend:
    leaq    (%rax,%rdi,8), %rax
    incq    %r10
    cmpq    %rdi, %r10
    jl      .L2j

    vzeroupper
    popq    %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
