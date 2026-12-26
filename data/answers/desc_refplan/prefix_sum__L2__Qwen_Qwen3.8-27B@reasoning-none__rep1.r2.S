    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # rax = running sum
    # rcx = index i
    # We'll use a simple loop

    xorl    %eax, %eax        # rax = 0 (running sum)
    xorl    %ecx, %ecx        # rcx = 0 (index)

.loop:
    # load a[i]
    # r8 = i * 8
    leaq    (%rsi,%rcx,8), %r8
    movq    (%r8), %r8        # r8 = a[i]

    # rax = rax + a[i]
    addq    %r8, %rax

    # store to out[i]
    leaq    (%rdx,%rcx,8), %r8
    movq    %rax, (%r8)

    # increment index
    incq    %rcx

    # compare i with n
    cmpq    %rdi, %rcx
    jl      .loop             # if i < n, continue

    ret

    .size prefix_sum, .-prefix_sum
