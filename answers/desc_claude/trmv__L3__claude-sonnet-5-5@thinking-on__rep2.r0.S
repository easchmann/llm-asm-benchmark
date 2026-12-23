    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r9               # row pointer
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorpd   %xmm0, %xmm0            # vector accumulator
    xorpd   %xmm1, %xmm1            # scalar accumulator
    xorl    %eax, %eax              # j = 0
    leaq    1(%r8), %r10            # count = i+1
    movq    %r10, %r11
    andq    $-4, %r11               # vector limit (multiple of 4)
.Lvec:
    cmpq    %r11, %rax
    jge     .Ltail
    movupd  (%r9,%rax,8), %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%r9,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm0
    addq    $4, %rax
    jmp     .Lvec
.Ltail:
    cmpq    %r10, %rax
    jge     .Lreduce
    movsd   (%r9,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    jmp     .Ltail
.Lreduce:
    movapd  %xmm0, %xmm2
    unpckhpd %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%r8,8)
    incq    %r8
    leaq    (%r9,%rdi,8), %r9       # next row
    jmp     .Lrow
.Ldone:
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
