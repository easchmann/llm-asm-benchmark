    .text
    .globl popcount
    .type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # System V: rdi = n, rsi = a, rdx = counts
    pushq   %r11
    testq   %rdi, %rdi
    jz      .Lend_popcount

.Lloop_popcount:
    movq    (%rsi), %rax

    # Step 1: x -= (x >> 1) & 0x5555...
    movq    %rax, %rcx
    shrq    $1, %rcx
    movabs  $0x5555555555555555, %r11
    andq    %r11, %rcx
    subq    %rcx, %rax

    # Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movabs  $0x3333333333333333, %r11
    andq    %r11, %rax
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r11, %rcx
    addq    %rcx, %rax

    # Step 3: x = (x + (x >> 4)) & 0x0F0F...
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    movabs  $0x0F0F0F0F0F0F0F0F, %r11
    andq    %r11, %rax

    # Step 4: Horizontal byte sum via multiply
    movabs  $0x0101010101010101, %r11
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop_popcount

.Lend_popcount:
    popq    %r11
    ret
    .size popcount, .-popcount
