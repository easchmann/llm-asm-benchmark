    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    xorl    %r9d, %r9d              # info
    xorl    %r8d, %r8d              # k
    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5               # abs mask
.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %r10               # p = k
    movq    %r8, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax               # k*n+k
    movsd   (%rsi,%rax,8), %xmm0
    andpd   %xmm5, %xmm0
    leaq    1(%r8), %r11
.Li:
    cmpq    %rdi, %r11
    jge     .Lid
    addq    %rdi, %rax
    movsd   (%rsi,%rax,8), %xmm1
    andpd   %xmm5, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lskip
    movq    %r11, %r10
    movapd  %xmm1, %xmm0
.Lskip:
    incq    %r11
    jmp     .Li
.Lid:
    movq    %r10, (%rdx,%r8,8)
    movq    %r10, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    movsd   (%rsi,%rax,8), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne     .Lnz
    jp      .Lnz
    testq   %r9, %r9
    jnz     .Lupd
    leaq    1(%r8), %r9
    jmp     .Lupd
.Lnz:
    cmpq    %r8, %r10
    je      .Lnoswap
    movq    %r8, %rbx
    imulq   %rdi, %rbx
    leaq    (%rsi,%rbx,8), %rbx
    movq    %r10, %r12
    imulq   %rdi, %r12
    leaq    (%rsi,%r12,8), %r12
    xorl    %ecx, %ecx
.Lsw:
    cmpq    %rdi, %rcx
    jge     .Lnoswap
    movsd   (%rbx,%rcx,8), %xmm1
    movsd   (%r12,%rcx,8), %xmm2
    movsd   %xmm2, (%rbx,%rcx,8)
    movsd   %xmm1, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lsw
.Lnoswap:
    movq    %r8, %rbx
    imulq   %rdi, %rbx
    leaq    (%rsi,%rbx,8), %rbx
    movsd   (%rbx,%r8,8), %xmm3     # pivot
    leaq    1(%r8), %r11
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
.Ldiv:
    cmpq    %rdi, %r11
    jge     .Lupd
    movsd   (%rsi,%rax,8), %xmm1
    divsd   %xmm3, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)
    addq    %rdi, %rax
    incq    %r11
    jmp     .Ldiv
.Lupd:
    movq    %r8, %rbx
    imulq   %rdi, %rbx
    leaq    (%rsi,%rbx,8), %rbx    # row k
    leaq    1(%r8), %r11
    movq    %r11, %r12
    imulq   %rdi, %r12
    leaq    (%rsi,%r12,8), %r12    # row i
.Lui:
    cmpq    %rdi, %r11
    jge     .Lknext
    movsd   (%r12,%r8,8), %xmm4
    leaq    1(%r8), %rcx
.Luj:
    cmpq    %rdi, %rcx
    jge     .Lujd
    movsd   (%rbx,%rcx,8), %xmm1
    mulsd   %xmm4, %xmm1
    movsd   (%r12,%rcx,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Luj
.Lujd:
    leaq    (%r12,%rdi,8), %r12
    incq    %r11
    jmp     .Lui
.Lknext:
    incq    %r8
    jmp     .Lk
.Ldone:
    movq    %r9, %rax
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
