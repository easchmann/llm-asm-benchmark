    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    # Simple loop using the Kernighan trick —
    # This version processes one element at a time, which is fine
    # for correctness. Using vectorization would need more complex
    # handling of the carry chain in the popcount accumulation loop.
    #
    # We'll just do the scalar loop exactly as given in C.

    xorl    %ecx, %ecx               # i = 0
.Lloop:
    cmpq    %rcx, %rdi
    jle     .Ldone

    movq    (%rsi,%rcx,8), %rax      # v = a[i]
    xorl    %r8d, %r8d               # c = 0

.Lcount_loop:
    testq   %rax, %rax
    je      .Lstore_count
    leaq    -1(%rax), %r9
    andq    %r9, %rax
    incq    %r8
    jmp     .Lcount_loop

.Lstore_count:
    movq    %r8, (%rdx,%rcx,8)       # counts[i] = c
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
