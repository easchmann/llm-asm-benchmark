    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out
    #
    # s = 0
    # for i in 0..n-1:
    #   s += a[i]
    #   out[i] = s

    movq    $0, %rax          # rax = s = 0
    movq    %rsi, %r8         # r8 = pointer to current a element
    movq    %rdx, %r9         # r9 = pointer to current out element
    movq    %rdi, %rcx        # rcx = i = n (will count down)
    # Actually, let's use a loop counter

    # Let me restructure: use rcx as remaining count
    # r8 points to a[i], r9 points to out[i]

    movq    %rsi, %r8         # r8 = a + i
    movq    %rdx, %r9         # r9 = out + i
    movq    %rdi, %rcx        # rcx = n (loop counter)
    xorq    %rax, %rax        # rax = s = 0

    .Lloop:
    movq    (%r8), %rdi       # rdi = a[i]
    addq    %rdi, %rax        # s = s + a[i]
    movq    %rax, (%r9)       # out[i] = s
    addq    $8, %r8           # r8 += 8
    addq    $8, %r9           # r9 += 8
    decq    %rcx              # i--
    jne     .Lloop

    ret

    .size prefix_sum, .-prefix_sum
