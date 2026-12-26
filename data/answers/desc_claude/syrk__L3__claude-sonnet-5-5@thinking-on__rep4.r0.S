    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    xorq    %r8, %r8                # i = 0
.Louter:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10     # Ai = A + i*m
    movq    %r8, %rbx
    imulq   %rdi, %rbx
    leaq    (%rdx,%rbx,8), %rbx     # Crow = C + i*n
    movq    %rcx, %r11              # Aj = A
    xorq    %r9, %r9                # j = 0
.Lj:
    cmpq    %r8, %r9
    jg      .Lnexti
    xorpd   %xmm2, %xmm2
    xorl    %eax, %eax              # k = 0
.Lk:
    cmpq    %rsi, %rax
    jge     .Lkdone
    movsd   (%r10,%rax,8), %xmm3
    mulsd   (%r11,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    jmp     .Lk
.Lkdone:
    mulsd   %xmm0, %xmm2            # alpha * sum
    movsd   (%rbx,%r9,8), %xmm3
    mulsd   %xmm1, %xmm3            # beta * C
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rbx,%r9,8)
    leaq    (%r11,%rsi,8), %r11     # Aj += m
    incq    %r9
    jmp     .Lj
.Lnexti:
    incq    %r8
    jmp     .Louter
.Ldone:
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
