    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorq    %r8, %r8                # i = 0
    movq    %rsi, %r9               # r9 = pointer to row i
    leaq    (,%rdi,8), %r10         # row stride in bytes
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator
    leaq    1(%r8), %r11            # count = i+1
    xorq    %rax, %rax              # j = 0
    movq    %r11, %rsi              # placeholder (rsi reused as limit)
    andq    $-4, %rsi               # vector limit
.Lvec:
    cmpq    %rsi, %rax
    jge     .Ltail
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec
.Ltail:
    cmpq    %r11, %rax
    jge     .Lreduce
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ltail
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r10, %r9               # next row
    incq    %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
