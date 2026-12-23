    .text
    .globl popcount
    .type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # System V: rdi = n, rsi = a, rdx = counts
    testq   %rdi, %rdi
    jz      .Lend

.Lloop:
    movq    (%rsi), %rax

    # Step 1: x -= (x >> 1) & 0x5555...
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax

    # Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    $0x3333333333333333, %rcx
    andq    $0x3333333333333333, %rax
    addq    %rcx, %rax

    # Step 3: x = (x + (x >> 4)) & 0x0F0F...
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    # Step 4: Horizontal byte sum via multiply
    movabs  $0x0101010101010101, %rcx
    imulq   %rcx, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Lend:
    ret
    .size popcount, .-popcount
