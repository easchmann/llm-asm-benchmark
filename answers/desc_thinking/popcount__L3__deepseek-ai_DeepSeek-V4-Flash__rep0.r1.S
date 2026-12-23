    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n
    # rsi = a
    # rdx = counts

    xorl    %r10d, %r10d        # i = 0

    # Process elements one by one (simple and correct)
.Lloop:
    cmpq    %r10, %rdi
    je      .Ldone

    movq    (%rsi,%r10,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%r10,8)

    incq    %r10
    jmp     .Lloop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret
    .size popcount, .-popcount
