.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n (element count)
    # RSI = a (input array)
    # RDX = out (output array)

    xorq    %rax, %rax        # running sum = 0
    xorq    %rcx, %rcx        # index i = 0
    testq   %rdi, %rdi        # check n
    jle     .Lend             # if n <= 0, return (n >= 1 per spec, but safe)

.Lloop:
    movq    (%rsi,%rcx,8), %r8   # load a[i]
    addq    %r8, %rax            # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)  # store out[i] = sum
    incq    %rcx                 # i++
    cmpq    %rdi, %rcx           # compare i with n
    jl      .Lloop               # if i < n, continue loop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
