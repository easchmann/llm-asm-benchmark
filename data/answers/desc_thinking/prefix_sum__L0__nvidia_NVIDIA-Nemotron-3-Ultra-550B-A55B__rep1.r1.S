.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)
    # Returns void

    movq    %rdi, %rax            # rax = n
    xorq    %rcx, %rcx            # rcx = running sum (s)
    xorq    %r8, %r8              # r8 = index (i)

    # Handle small n (<= 3) without entering the unrolled loop
    cmpq    $3, %rax
    jle     .Lcleanup_check

    # Main loop: process 4 elements per iteration
    .p2align 4
.Lloop4:
    prefetcht0 256(%rsi,%r8,8)    # Prefetch input ahead

    addq    (%rsi,%r8,8), %rcx
    movq    %rcx, (%rdx,%r8,8)

    addq    8(%rsi,%r8,8), %rcx
    movq    %rcx, 8(%rdx,%r8,8)

    addq    16(%rsi,%r8,8), %rcx
    movq    %rcx, 16(%rdx,%r8,8)

    addq    24(%rsi,%r8,8), %rcx
    movq    %rcx, 24(%rdx,%r8,8)

    addq    $4, %r8
    cmpq    %r8, %rax
    jg      .Lloop4

    # Cleanup for remaining 0-3 elements
.Lcleanup_check:
    cmpq    %r8, %rax
    jle     .Lreturn

.Lcleanup_loop:
    addq    (%rsi,%r8,8), %rcx
    movq    %rcx, (%rdx,%r8,8)
    incq    %r8
    cmpq    %r8, %rax
    jg      .Lcleanup_loop

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
