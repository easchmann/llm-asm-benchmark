.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl    %eax, %eax          # i = 0
    xorq    %r8, %r8            # s = 0
    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n / 4 (number of 4-element chunks)
    jz      .Lremainder         # if n < 4, skip vector loop

.Lloop4:
    # Process 4 elements
    movq    (%rsi,%rax,8), %r9
    addq    %r9, %r8
    movq    %r8, (%rdx,%rax,8)

    movq    8(%rsi,%rax,8), %r9
    addq    %r9, %r8
    movq    %r8, 8(%rdx,%rax,8)

    movq    16(%rsi,%rax,8), %r9
    addq    %r9, %r8
    movq    %r8, 16(%rdx,%rax,8)

    movq    24(%rsi,%rax,8), %r9
    addq    %r9, %r8
    movq    %r8, 24(%rdx,%rax,8)

    addq    $4, %rax            # i += 4
    decq    %rcx
    jnz     .Lloop4

.Lremainder:
    # Handle remaining 0-3 elements
    subq    %rax, %rdi          # rdi = n - i (remaining count)
    jz      .Lend

.Lloop1:
    movq    (%rsi,%rax,8), %r9
    addq    %r9, %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    decq    %rdi
    jnz     .Lloop1

.Lend:
    ret
.size prefix_sum, .-prefix_sum
