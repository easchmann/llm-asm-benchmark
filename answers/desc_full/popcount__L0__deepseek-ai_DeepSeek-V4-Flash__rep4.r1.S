    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Function arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    xorq    %r8, %r8            # i = 0

.Lloop:
    cmpq    %r8, %rdi           # i < n?
    jle     .Ldone              # if i >= n, exit

    movq    (%rsi,%r8,8), %rax  # v = a[i]
    xorl    %ecx, %ecx          # c = 0

.Lcount:
    testq   %rax, %rax
    jz      .Lstore
    leaq    -1(%rax), %r9       # v-1
    andq    %r9, %rax           # v &= v-1
    incq    %rcx                # c++
    jmp     .Lcount

.Lstore:
    movq    %rcx, (%rdx,%r8,8)  # counts[i] = c
    incq    %r8                 # i++
    jmp     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
