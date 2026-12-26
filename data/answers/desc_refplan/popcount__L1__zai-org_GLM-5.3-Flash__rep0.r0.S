    .text
    .globl popcount
    .type   popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# System V: n -> rdi, a -> rsi, counts -> rdx
popcount:
    # constant masks, loaded once
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    testq   %rdi, %rdi
    jle     .Ldone

    # load value
    movq    (%rsi), %rax

    # v = v - ((v >> 1) & M55)   -> 2-bit field counts
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & M33) + ((v >> 2) & M33) -> 4-bit field counts
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & M0F  -> 8-bit field counts
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # v = (v * M01) >> 56       -> total byte-sum in low byte
    imulq   %r11, %rax
    shrq    $56, %rax

    # store count
    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lloop

.Ldone:
    ret
    .size   popcount, . - popcount
