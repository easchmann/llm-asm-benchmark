.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)

    movq    %rdi, %rcx            # rcx = remaining count (n)
    xorq    %rax, %rax            # rax = running sum (s)
    xorq    %r8, %r8              # r8 = index (i)

    # Check if we have at least 4 elements for the unrolled loop
    cmpq    $3, %rcx
    jle     .Lcleanup             # If n <= 3, skip to cleanup

    .p2align 4
.Lloop4:
    prefetcht0 256(%rsi,%r8,8)    # Prefetch input ahead

    addq    (%rsi,%r8,8), %rax
    movq    %rax, (%rdx,%r8,8)

    addq    8(%rsi,%r8,8), %rax
    movq    %rax, 8(%rdx,%r8,8)

    addq    16(%rsi,%r8,8), %rax
    movq    %rax, 16(%rdx,%r8,8)

    addq    24(%rsi,%r8,8), %rax
    movq    %rax, 24(%rdx,%r8,8)

    addq    $4, %r8               # Advance index by 4
    subq    $4, %rcx              # Decrease remaining count by 4
    cmpq    $4, %rcx              # Check if at least 4 remain
    jge     .Lloop4               # If so, continue

    # Cleanup for remaining 0-3 elements (rcx is 0, 1, 2, or 3)
.Lcleanup:
    testq   %rcx, %rcx
    jz      .Lreturn

.Lcleanup_loop:
    addq    (%rsi,%r8,8), %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    decq    %rcx
    jnz     .Lcleanup_loop

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
