    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorl    %r8d, %r8d              # j = 0
    leaq    0(,%rdi,8), %rdx        # row stride in bytes
.Lj:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %r10
    imulq   %rdx, %r10
    addq    %rsi, %r10              # r10 = &A[j*n]
    movq    %r8, %r9                # i = j
    movq    %r10, %r11              # r11 = &A[i*n]
.Li:
    movsd   (%r11,%r8,8), %xmm0     # A[i][j]
    xorpd   %xmm1, %xmm1
    xorl    %ecx, %ecx
.Lk:
    cmpq    %r8, %rcx
    jge     .Lkd
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   (%r10,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk
.Lkd:
    subsd   %xmm1, %xmm0
    cmpq    %r8, %r9
    jne     .Loff
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0            # s > 0 ? (false if NaN)
    jbe     .Lfail
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r10,%r8,8)
    jmp     .Lnext
.Loff:
    divsd   (%r10,%r8,8), %xmm0
    movsd   %xmm0, (%r11,%r8,8)
.Lnext:
    incq    %r9
    addq    %rdx, %r11
    cmpq    %rdi, %r9
    jl      .Li
    incq    %r8
    jmp     .Lj
.Ldone:
    xorl    %eax, %eax
    ret
.Lfail:
    leaq    1(%r8), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
