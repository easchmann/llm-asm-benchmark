    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorq    %r8, %r8            # i = 0
    movq    %rdi, %r10
    shlq    $3, %r10            # row stride bytes
    movq    %rsi, %rax          # rax = current row pointer
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r9, %r9            # j = 0
    leaq    1(%r8), %r11        # len = i+1
    movq    %r11, %rsi
    andq    $-4, %rsi           # vector limit
.Lvec:
    cmpq    %rsi, %r9
    jge     .Lreduce
    vmovupd (%rax,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq    %r11, %r9
    jge     .Lstore
    vmovsd  (%rax,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Ltail
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r10, %rax
    incq    %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
