    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    leaq    0(,%rdi,8), %r10        # row stride in bytes
    xorl    %r8d, %r8d              # j = 0
    movq    %rsi, %r9               # pointer to row j
.Lj:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorpd   %xmm1, %xmm1            # sum = 0
    xorl    %ecx, %ecx
.Ld:
    cmpq    %r8, %rcx
    jge     .Ldd
    movsd   (%r9,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Ld
.Ldd:
    movsd   (%r9,%r8,8), %xmm0
    subsd   %xmm1, %xmm0            # d
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0            # d > 0 ?
    jbe     .Lfail                  # false or NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)
    leaq    (%r9,%r10), %r11        # row i = j+1
    leaq    1(%r8), %rdx
.Li:
    cmpq    %rdi, %rdx
    jge     .Lnext
    xorpd   %xmm1, %xmm1
    xorl    %ecx, %ecx
.Lk:
    cmpq    %r8, %rcx
    jge     .Lkd
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   (%r9,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk
.Lkd:
    movsd   (%r11,%r8,8), %xmm2
    subsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%r11,%r8,8)
    addq    %r10, %r11
    incq    %rdx
    jmp     .Li
.Lnext:
    addq    %r10, %r9
    incq    %r8
    jmp     .Lj
.Lfail:
    leaq    1(%r8), %rax
    ret
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
