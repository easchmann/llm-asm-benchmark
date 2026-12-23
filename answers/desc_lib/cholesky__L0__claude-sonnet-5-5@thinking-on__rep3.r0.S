    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorl    %r8d, %r8d              # j = 0
    movq    %rdi, %r10
    shlq    $3, %r10                # stride = n*8
    movq    %rsi, %r11              # row j pointer
.Ljloop:
    cmpq    %rdi, %r8
    jge     .Ldone
    movsd   (%r11,%r8,8), %xmm0
    xorl    %ecx, %ecx
.Ldk:
    cmpq    %r8, %rcx
    jge     .Ldkend
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldk
.Ldkend:
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja      .Lpos
    leaq    1(%r8), %rax
    ret
.Lpos:
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    leaq    1(%r8), %r9             # i = j+1
    leaq    (%r11,%r10), %rdx       # row i pointer
.Liloop:
    cmpq    %rdi, %r9
    jge     .Liend
    movsd   (%rdx,%r8,8), %xmm1
    xorl    %ecx, %ecx
.Lik:
    cmpq    %r8, %rcx
    jge     .Likend
    movsd   (%rdx,%rcx,8), %xmm3
    mulsd   (%r11,%rcx,8), %xmm3
    subsd   %xmm3, %xmm1
    incq    %rcx
    jmp     .Lik
.Likend:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%r8,8)
    incq    %r9
    addq    %r10, %rdx
    jmp     .Liloop
.Liend:
    incq    %r8
    addq    %r10, %r11
    jmp     .Ljloop
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
