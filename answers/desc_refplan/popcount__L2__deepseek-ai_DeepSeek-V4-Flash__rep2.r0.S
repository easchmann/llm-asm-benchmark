.globl popcount
popcount:
    testq   %rdi, %rdi
    jle     .Lreturn               # if n <= 0, nothing to do (defensive)

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    movq    (%rsi), %rax           # v = *a
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax             # v -= (v >> 1) & 0x5555...

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax             # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax             # v = (v + (v >> 4)) & 0x0f0f...

    imulq   %r11, %rax             # v *= 0x0101...
    shrq    $56, %rax              # v >> 56

    movq    %rax, (%rdx)           # *counts = v

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Lreturn:
    ret
