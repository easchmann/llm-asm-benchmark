    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Arguments: rdi = n, rsi = data, rdx = nbins, rcx = hist
    movq    %rdi, %r8               # Preserve n
    movq    %rcx, %r9               # Preserve hist base address

    # Zero hist[0 .. nbins-1].
    movq    %rcx, %rdi
    movq    %rdx, %rcx
    xorl    %eax, %eax
    rep stosq

    # Process four data elements per iteration where possible.
    movq    %r8, %r11
    andq    $-4, %r11               # n rounded down to a multiple of 4
    xorl    %eax, %eax              # i = 0
    testq   %r11, %r11
    je      .Ltail

    .p2align 4
.Lloop4:
    movq    (%rsi,%rax,8), %rdx
    addq    $1, (%r9,%rdx,8)
    movq    8(%rsi,%rax,8), %rdx
    addq    $1, (%r9,%rdx,8)
    movq    16(%rsi,%rax,8), %rdx
    addq    $1, (%r9,%rdx,8)
    movq    24(%rsi,%rax,8), %rdx
    addq    $1, (%r9,%rdx,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %r8, %rax
    jae     .Ldone

    .p2align 4
.Ltail_loop:
    movq    (%rsi,%rax,8), %rdx
    addq    $1, (%r9,%rdx,8)
    incq    %rax
    cmpq    %r8, %rax
    jb      .Ltail_loop

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
