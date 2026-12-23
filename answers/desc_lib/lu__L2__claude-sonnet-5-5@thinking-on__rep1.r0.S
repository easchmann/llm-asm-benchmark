    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rdi, %r10
    shlq    $3, %r10            # row stride in bytes
    xorl    %r8d, %r8d          # k
    xorl    %r9d, %r9d          # info
    movq    %rsi, %rbx          # pointer to row k
    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5           # abs mask
.Lk:
    leaq    (%rbx,%r8,8), %rcx  # &A[k][k]
    movsd   (%rcx), %xmm0
    andpd   %xmm5, %xmm0
    movq    %r8, %r11           # p = k
    leaq    1(%r8), %r12        # i = k+1
    movq    %rcx, %r13
    addq    %r10, %r13
.Lsrch:
    cmpq    %rdi, %r12
    jge     .Lsdone
    movsd   (%r13), %xmm1
    andpd   %xmm5, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lskip
    movapd  %xmm1, %xmm0
    movq    %r12, %r11
.Lskip:
    addq    %r10, %r13
    incq    %r12
    jmp     .Lsrch
.Lsdone:
    movq    %r11, (%rdx,%r8,8)
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .Lnz
    jp      .Lnz
    testq   %r9, %r9
    jnz     .Lnext
    leaq    1(%r8), %r9
    jmp     .Lnext
.Lnz:
    cmpq    %r8, %r11
    je      .Lnoswap
    movq    %r11, %r13
    imulq   %r10, %r13
    addq    %rsi, %r13          # row p
    xorl    %r12d, %r12d
.Lswap:
    cmpq    %rdi, %r12
    jge     .Lnoswap
    movq    (%rbx,%r12,8), %rax
    movq    (%r13,%r12,8), %r14
    movq    %r14, (%rbx,%r12,8)
    movq    %rax, (%r13,%r12,8)
    incq    %r12
    jmp     .Lswap
.Lnoswap:
    leaq    (%rbx,%r8,8), %rcx
    movsd   (%rcx), %xmm2       # pivot
    leaq    (,%r8,8), %r14
    leaq    1(%r8), %r11        # i
    movq    %rbx, %r13
    addq    %r10, %r13          # row i
.Lrow:
    cmpq    %rdi, %r11
    jge     .Lnext
    movsd   (%r13,%r14), %xmm1
    divsd   %xmm2, %xmm1
    movsd   %xmm1, (%r13,%r14)
    movapd  %xmm1, %xmm3
    unpcklpd %xmm3, %xmm3
    leaq    1(%r8), %rax        # j
.Lcol:
    leaq    2(%rax), %r12
    cmpq    %rdi, %r12
    jg      .Ltail
    movupd  (%rbx,%rax,8), %xmm4
    mulpd   %xmm3, %xmm4
    movupd  (%r13,%rax,8), %xmm6
    subpd   %xmm4, %xmm6
    movupd  %xmm6, (%r13,%rax,8)
    movq    %r12, %rax
    jmp     .Lcol
.Ltail:
    cmpq    %rdi, %rax
    jge     .Lrowend
    movsd   (%rbx,%rax,8), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%r13,%rax,8), %xmm6
    subsd   %xmm4, %xmm6
    movsd   %xmm6, (%r13,%rax,8)
.Lrowend:
    addq    %r10, %r13
    incq    %r11
    jmp     .Lrow
.Lnext:
    addq    %r10, %rbx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lk
    movq    %r9, %rax
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
