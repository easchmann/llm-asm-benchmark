    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    movq    24(%rsp), %r10          # w
    movq    32(%rsp), %r11          # x
    movq    40(%rsp), %rax          # y
    # Phase 1+2: update A and accumulate x
    xorl    %ebx, %ebx
.Li1:
    movsd   (%rdx,%rbx,8), %xmm2    # u1[i]
    movsd   (%r8,%rbx,8), %xmm3     # u2[i]
    movsd   (%rax,%rbx,8), %xmm4    # y[i]
    xorl    %r12d, %r12d
.Lj1:
    movsd   (%rcx,%r12,8), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   (%r9,%r12,8), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    addsd   (%rsi,%r12,8), %xmm5
    movsd   %xmm5, (%rsi,%r12,8)
    mulsd   %xmm1, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   (%r11,%r12,8), %xmm5
    movsd   %xmm5, (%r11,%r12,8)
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lj1
    leaq    (%rsi,%rdi,8), %rsi
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Li1
    # x += z
    movq    48(%rsp), %rax          # z
    xorl    %r12d, %r12d
.Lz:
    movsd   (%r11,%r12,8), %xmm5
    addsd   (%rax,%r12,8), %xmm5
    movsd   %xmm5, (%r11,%r12,8)
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lz
    # rewind A pointer by n*n*8
    movq    %rdi, %rax
    imulq   %rdi, %rax
    shlq    $3, %rax
    subq    %rax, %rsi
    # Phase 3: w += alpha * A x
    xorl    %ebx, %ebx
.Li3:
    xorpd   %xmm2, %xmm2
    xorl    %r12d, %r12d
.Lj3:
    movsd   (%rsi,%r12,8), %xmm5
    mulsd   (%r11,%r12,8), %xmm5
    addsd   %xmm5, %xmm2
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lj3
    mulsd   %xmm0, %xmm2
    addsd   (%r10,%rbx,8), %xmm2
    movsd   %xmm2, (%r10,%rbx,8)
    leaq    (%rsi,%rdi,8), %rsi
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Li3
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
