    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorq    %r8, %r8            # j
    movq    %rsi, %r9           # pointer to row j
    movq    %rdi, %rax
    shlq    $3, %rax            # row stride in bytes
.Lj:
    cmpq    %rdi, %r8
    jge     .Ldone
    movsd   (%r9,%r8,8), %xmm0
    xorq    %rcx, %rcx
.Ld:
    cmpq    %r8, %rcx
    jge     .Ldd
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ld
.Ldd:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0        # d vs 0
    jbe     .Lfail              # not d > 0 (also NaN)
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)
    leaq    1(%r8), %r11        # i
    leaq    (%r9,%rax), %rdx    # pointer to row i
.Li:
    cmpq    %rdi, %r11
    jge     .Lnext
    movsd   (%rdx,%r8,8), %xmm1
    xorq    %rcx, %rcx
.Lk:
    cmpq    %r8, %rcx
    jge     .Lkd
    movsd   (%rdx,%rcx,8), %xmm2
    mulsd   (%r9,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk
.Lkd:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%r8,8)
    incq    %r11
    addq    %rax, %rdx
    jmp     .Li
.Lnext:
    incq    %r8
    addq    %rax, %r9
    jmp     .Lj
.Ldone:
    xorl    %eax, %eax
    ret
.Lfail:
    leaq    1(%r8), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
