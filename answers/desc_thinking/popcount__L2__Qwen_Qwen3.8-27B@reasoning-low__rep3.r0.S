    .globl popcount

popcount:
    # rdi = n
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)
    # Leaf function, uses only caller-saved registers (rax, rcx)

    .Lloop:
        testq %rdi, %rdi
        jle   .Ldone

        movq  (%rsi), %rax
        popcntq %rax, %rax
        movq  %rax, (%rdx)

        addq  $8, %rsi
        addq  $8, %rdx
        decq  %rdi
        jmp   .Lloop

    .Ldone:
        ret
