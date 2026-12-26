    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    xorq    %r8, %r8            # info
    xorl    %ecx, %ecx          # k
    leaq    (,%rdi,8), %r9      # row stride in bytes
    movq    %rsi, %r10          # pointer to row k
    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5           # abs mask
.Lk:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movsd   (%r10,%rcx,8), %xmm0
    andpd   %xmm5, %xmm0
    movq    %rcx, %r11          # p = k
    leaq    1(%rcx), %rax       # i
    leaq    (%r10,%r9), %rbx    # row i pointer
.Lscan:
    cmpq    %rdi, %rax
    jge     .Lscand
    movsd   (%rbx,%rcx,8), %xmm2
    andpd   %xmm5, %xmm2
    ucomisd %xmm0, %xmm2
    jbe     .Lnx
    movapd  %xmm2, %xmm0
    movq    %rax, %r11
.Lnx:
    addq    %r9, %rbx
    incq    %rax
    jmp     .Lscan
.Lscand:
    movq    %r11, (%rdx,%rcx,8)
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jne     .Lnz
    jp      .Lnz
    testq   %r8, %r8
    jnz     .Lnext
    leaq    1(%rcx), %r8
    jmp     .Lnext
.Lnz:
    cmpq    %rcx, %r11
    je      .Lnoswap
    movq    %r11, %rax
    imulq   %r9, %rax
    leaq    (%rsi,%rax), %rbx   # row p
    xorl    %eax, %eax
.Lsw:
    cmpq    %rdi, %rax
    jge     .Lnoswap
    movsd   (%r10,%rax,8), %xmm2
    movsd   (%rbx,%rax,8), %xmm3
    movsd   %xmm3, (%r10,%rax,8)
    movsd   %xmm2, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lsw
.Lnoswap:
    movsd   (%r10,%rcx,8), %xmm0    # pivot
    leaq    1(%rcx), %rax
    leaq    (%r10,%r9), %rbx
.Li:
    cmpq    %rdi, %rax
    jge     .Lnext
    movsd   (%rbx,%rcx,8), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rcx,8)
    leaq    1(%rcx), %r12
.Lj:
    cmpq    %rdi, %r12
    jge     .Lin
    movsd   (%r10,%r12,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rbx,%r12,8), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%rbx,%r12,8)
    incq    %r12
    jmp     .Lj
.Lin:
    addq    %r9, %rbx
    incq    %rax
    jmp     .Li
.Lnext:
    addq    %r9, %r10
    incq    %rcx
    jmp     .Lk
.Ldone:
    movq    %r8, %rax
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
