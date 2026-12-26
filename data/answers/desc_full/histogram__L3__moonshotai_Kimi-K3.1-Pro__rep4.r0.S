    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Save n and the histogram base, then zero hist[0..nbins-1].
    movq    %rdi, %r8              # r8 = n
    movq    %rcx, %r9              # r9 = hist
    movq    %rcx, %rdi             # destination for stosq
    movq    %rdx, %rcx             # number of qwords to zero
    xorl    %eax, %eax
    rep stosq

    # Process four input elements per iteration.
    cmpq    $4, %r8
    jb      .Ltail

.Lloop4:
    movq    0(%rsi), %rax
    movq    8(%rsi), %rdx
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11

    incq    (%r9,%rax,8)
    incq    (%r9,%rdx,8)
    incq    (%r9,%r10,8)
    incq    (%r9,%r11,8)

    addq    $32, %rsi
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lloop4

.Ltail:
    testq   %r8, %r8
    je      .Ldone

.Ltail_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%r9,%rax,8)
    decq    %r8
    jne     .Ltail_loop

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
