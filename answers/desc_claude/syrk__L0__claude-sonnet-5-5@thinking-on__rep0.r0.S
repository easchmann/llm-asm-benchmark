    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    movq    %rdi, %rbx
    shlq    $3, %rbx            # C row stride in bytes
    shlq    $3, %rsi            # A row stride in bytes (m*8)
    movq    %rcx, %r11          # pointer to A row i
    xorl    %r8d, %r8d          # i
.Li:
    movq    %rcx, %rax          # pointer to A row j
    xorl    %r9d, %r9d          # j
.Lj:
    movsd   (%rdx,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    xorl    %r10d, %r10d
.Lk:
    movsd   (%r11,%r10), %xmm3
    mulsd   %xmm0, %xmm3
    mulsd   (%rax,%r10), %xmm3
    addsd   %xmm3, %xmm2
    addq    $8, %r10
    cmpq    %rsi, %r10
    jb      .Lk
    movsd   %xmm2, (%rdx,%r9,8)
    addq    %rsi, %rax
    incq    %r9
    cmpq    %r8, %r9
    jbe     .Lj
    addq    %rbx, %rdx
    addq    %rsi, %r11
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Li
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
