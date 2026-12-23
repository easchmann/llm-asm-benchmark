.globl popcount
popcount:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r8          # i = n
    movq %rsi, %r9          # a_ptr
    movq %rdx, %r10         # counts_ptr

    movq %rdi, %r12
    shrq $1, %r12           # q = n / 2
    movq %rdi, %r13
    andq $1, %r13           # r = n % 2

    xorq %rcx, %rcx         # vector loop counter

vector_loop:
    cmpq %r12, %rcx
    jae scalar_remainder

    movdqu (%r9), %xmm0     # load 2 unsigned longs
    movq %xmm0, %rax
    popcnt %rax, %rax
    movq %rax, (%r10)

    pextrq $1, %xmm0, %rax
    popcnt %rax, %rax
    movq %rax, 8(%r10)

    addq $16, %r9
    addq $16, %r10
    incq %rcx
    jmp vector_loop

scalar_remainder:
    testq %r13, %r13
    jz done

    movq (%r9), %rax
    popcnt %rax, %rax
    movq %rax, (%r10)

done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
