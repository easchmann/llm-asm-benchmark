    .text
    .globl popcount
    .type popcount, @function
popcount:
    # %rdi = n, %rsi = a, %rdx = counts
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # n
    movq    $0, %r13        # index i

.Lloop:
    cmpq    %r13, %r12
    jge     .Lend

    # Load a[i]
    movq    (%rsi, %r13, 8), %rax

    # Popcount using SWAR
    movq    %rax, %rcx
    movq    $0x5555555555555555, %r14
    andq    %r14, %rcx
    subq    %rcx, %rax

    movq    $0x3333333333333333, %r14
    andq    %r14, %rax
    movq    %rax, %rcx
    shrq    $2, %rcx
    addq    %rcx, %rax

    movq    $0x0f0f0f0f0f0f0f0f, %r14
    andq    %r14, %rax
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax

    # Sum all bytes
    movq    $0x0101010101010101, %r14
    mulq    %r14
    shrq    $56, %rax

    # Store result
    movq    %rax, (%rdx, %r13, 8)

    incq    %r13
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
