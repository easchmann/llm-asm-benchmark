    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    leaq    (,%rdi,8), %r10          # row stride in bytes
    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5                # abs mask
    xorl    %r8d, %r8d               # k
    xorl    %r9d, %r9d               # info
.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %r11
    imulq   %r10, %r11
    addq    %rsi, %r11               # row k pointer
    movq    %r8, %rax                # p = k
    leaq    (,%r8,8), %r12           # k*8
    movsd   (%r11,%r12), %xmm0
    andpd   %xmm5, %xmm0
    leaq    1(%r8), %rcx
    leaq    (%r11,%r10), %rbx
    addq    %r12, %rbx
.Lsearch:
    cmpq    %rdi, %rcx
    jge     .Lsdone
    movsd   (%rbx), %xmm1
    andpd   %xmm5, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lskip
    movapd  %xmm1, %xmm0
    movq    %rcx, %rax
.Lskip:
    addq    %r10, %rbx
    incq    %rcx
    jmp     .Lsearch
.Lsdone:
    movq    %rax, (%rdx,%r8,8)
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lnz
    je      .Lzero
.Lnz:
    cmpq    %r8, %rax
    je      .Lnoswap
    imulq   %r10, %rax
    addq    %rsi, %rax               # row p pointer
    xorl    %ebx, %ebx
.Lswap:
    movsd   (%r11,%rbx), %xmm1
    movsd   (%rax,%rbx), %xmm2
    movsd   %xmm2, (%r11,%rbx)
    movsd   %xmm1, (%rax,%rbx)
    addq    $8, %rbx
    cmpq    %r10, %rbx
    jb      .Lswap
.Lnoswap:
    movsd   (%r11,%r12), %xmm3
    leaq    (%r11,%r10), %rbx
    addq    %r12, %rbx
    leaq    1(%r8), %rcx
.Ldiv:
    cmpq    %rdi, %rcx
    jge     .Lupd
    movsd   (%rbx), %xmm1
    divsd   %xmm3, %xmm1
    movsd   %xmm1, (%rbx)
    addq    %r10, %rbx
    incq    %rcx
    jmp     .Ldiv
.Lzero:
    testq   %r9, %r9
    jnz     .Lupd
    leaq    1(%r8), %r9
.Lupd:
    leaq    8(%r12), %r12            # start column offset (k+1)*8
    leaq    1(%r8), %rcx
    leaq    (%r11,%r10), %rbx        # row i pointer
.Lrow:
    cmpq    %rdi, %rcx
    jge     .Lnextk
    movsd   -8(%rbx,%r12), %xmm4
    movq    %r12, %rax
.Linner:
    cmpq    %r10, %rax
    jae     .Lendin
    movsd   (%r11,%rax), %xmm1
    mulsd   %xmm4, %xmm1
    movsd   (%rbx,%rax), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%rax)
    addq    $8, %rax
    jmp     .Linner
.Lendin:
    addq    %r10, %rbx
    incq    %rcx
    jmp     .Lrow
.Lnextk:
    incq    %r8
    jmp     .Lk
.Ldone:
    movq    %r9, %rax
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
