# popcount.s
# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = a
#   %rdx = counts

    .text
    .globl popcount
    .p2align 4

popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = a
    movq    %rdx, %r14        # r14 = counts

    testq   %r12, %r12
    jle     .Ldone

.Lloop:
    movq    (%r13), %rax      # load a[i]

    # Step 1: count bits in each 2-bit field
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax

    # Step 2: count bits in each 4-bit field
    movq    %rax, %rcx
    andq    $0x3333333333333333, %rcx
    shrq    $2, %rax
    andq    $0x3333333333333333, %rax
    addq    %rcx, %rax

    # Step 3: count bits in each 8-bit field
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    # Step 4: sum all bytes
    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax

    # Result is in low 7 bits of %rax (max 64)
    andq    $0x3F, %rax

    movq    %rax, (%r14)      # store as long

    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
