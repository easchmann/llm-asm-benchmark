    .section .rodata
    .align 16
.Lc125:
    .double 0.125
    .double 0.125

    .text

.macro SWEEP src, dst
    mov     $1, %rbx
.Li\@:
    cmp     %rbp, %rbx
    jg      .Ldone\@
    mov     $1, %r11
.Lj\@:
    cmp     %rbp, %r11
    jg      .Lnext_i\@

    mov     %rbx, %rdx
    imul    %r12, %rdx
    mov     %r11, %rax
    imul    %r14, %rax
    add     %rdx, %rax
    lea     (\dst,%rax), %rcx
    add     \src, %rax

    mov     $1, %r10
.Lkvec\@:
    mov     %rbp, %rdx
    dec     %rdx
    cmp     %rdx, %r10
    jg      .Lktail\@

    lea     (%rax,%r10,8), %rdx

    movupd  (%rdx), %xmm0
    movupd  (%rdx,%r12), %xmm1
    movupd  (%rdx,%r13), %xmm3
    addpd   %xmm3, %xmm1
    movupd  (%rdx,%r14), %xmm3
    addpd   %xmm3, %xmm1
    movupd  (%rdx,%r15), %xmm3
    addpd   %xmm3, %xmm1
    movupd  8(%rdx), %xmm3
    addpd   %xmm3, %xmm1
    movupd  -8(%rdx), %xmm3
    addpd   %xmm3, %xmm1

    movapd  %xmm0, %xmm2
    addpd   %xmm0, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm0, %xmm0
    subpd   %xmm0, %xmm1
    mulpd   .Lc125(%rip), %xmm1
    addpd   %xmm2, %xmm1

    movupd  %xmm1, (%rcx,%r10,8)
    add     $2, %r10
    jmp     .Lkvec\@

.Lktail\@:
    cmp     %rbp, %r10
    jg      .Lnext_j\@

    lea     (%rax,%r10,8), %rdx

    movsd   (%rdx), %xmm0
    movsd   (%rdx,%r12), %xmm1
    addsd   (%rdx,%r13), %xmm1
    addsd   (%rdx,%r14), %xmm1
    addsd   (%rdx,%r15), %xmm1
    addsd   8(%rdx), %xmm1
    addsd   -8(%rdx), %xmm1

    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm1
    mulsd   .Lc125(%rip), %xmm1
    addsd   %xmm2, %xmm1

    movsd   %xmm1, (%rcx,%r10,8)
    inc     %r10
    jmp     .Lktail\@

.Lnext_j\@:
    inc     %r11
    jmp     .Lj\@
.Lnext_i\@:
    inc     %rbx
    jmp     .Li\@
.Ldone\@:
.endm

    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r8
    mov     %rcx, %r9

    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r12
    neg     %rax
    mov     %rax, %r13

    mov     %rsi, %r14
    shl     $3, %r14
    mov     %r14, %r15
    neg     %r15

    lea     -2(%rsi), %rbp

    test    %rdi, %rdi
    jle     .Lret

.Lstep:
    SWEEP   %r8, %r9
    SWEEP   %r9, %r8
    dec     %rdi
    jne     .Lstep

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
