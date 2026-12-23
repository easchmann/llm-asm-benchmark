.file "popcount.s"

.section .text
.globl popcount
.type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    testq   %rdi, %rdi
    jz      .Lreturn             # if n == 0, return (though n >= 1 per spec)

    # Load constant masks
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    # Load current element
    movq    (%rsi), %rax

    # v = v - ((v >> 1) & 0x5555555555555555)
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # v = (v * 0x0101010101010101) >> 56
    imulq   %r11, %rax
    shrq    $56, %rax

    # Store result
    movq    %rax, (%rdx)

    # Advance pointers
    addq    $8, %rsi
    addq    $8, %rdx

    # Decrement counter
    decq    %rdi
    jnz     .Lloop

.Lreturn:
    ret

.size popcount, .-popcount
.section .note.GNU-stack,"",@progbits
