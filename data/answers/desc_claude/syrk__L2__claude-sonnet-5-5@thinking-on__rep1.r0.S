    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %r12
    pushq   %r13
    movq    %rsi, %r12
    shlq    $3, %r12            # m*8
    movq    %rdi, %r13
    shlq    $3, %r13            # n*8
    xorq    %r8, %r8            # i
    movq    %rcx, %r11          # row i of A
    # rdx = row i of C
.Louter:
    xorq    %r9, %r9            # j
    movq    %rcx, %r10          # row j of A
.Linner:
    xorpd   %xmm2, %xmm2
    xorq    %rax, %rax
.Lk:
    movsd   (%r11,%rax,8), %xmm3
    mulsd   (%r10,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jne     .Lk
    mulsd   %xmm0, %xmm2
    movsd   (%rdx,%r9,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%r9,8)
    addq    %r12, %r10
    incq    %r9
    cmpq    %r8, %r9
    jle     .Linner
    addq    %r12, %r11
    addq    %r13, %rdx
    incq    %r8
    cmpq    %rdi, %r8
    jne     .Louter
    popq    %r13
    popq    %r12
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
