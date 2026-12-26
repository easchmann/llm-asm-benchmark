    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorl    %r8d, %r8d              # i
    movq    %rsi, %r10              # pointer to row i
.Li:
    cmpq    %rdi, %r8
    jae     .Ldone
    xorl    %r9d, %r9d              # j
    movq    %rsi, %r11              # pointer to row j
.Lj:
    vmovsd  (%r10,%r9,8), %xmm0     # s = A[i][j]
    xorl    %ecx, %ecx              # k
.Lk:
    cmpq    %r9, %rcx
    jae     .Lkd
    vmovsd  (%r10,%rcx,8), %xmm1
    vmulsd  (%r11,%rcx,8), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lk
.Lkd:
    cmpq    %r8, %r9
    jne     .Loff
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0           # s vs 0
    jbe     .Lfail                  # s <= 0 or NaN
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r9,8)
    jmp     .Lnext
.Loff:
    vdivsd  (%r11,%r9,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r9,8)
.Lnext:
    incq    %r9
    leaq    (%r11,%rdi,8), %r11
    cmpq    %r8, %r9
    jbe     .Lj
    incq    %r8
    leaq    (%r10,%rdi,8), %r10
    jmp     .Li
.Lfail:
    leaq    1(%r8), %rax
    ret
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
