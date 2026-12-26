    .text
    .globl popcount
    .type popcount, @function

popcount:
    /* rdi = n, rsi = a, rdx = counts */
    movq    %rdx, %r8           /* r8 = counts */
    cmpq    $0, %rdi
    jle     .Ldone

    /* Constants */
    movabsq $0x5555555555555555, %r9   /* m1 */
    movabsq $0x3333333333333333, %r10  /* m2 */
    movabsq $0x0F0F0F0F0F0F0F0F, %r11  /* m4 */
    movabsq $0x0101010101010101, %rcx  /* hm */

.Lscalar:
    movq    (%rsi), %rax
    movq    %rax, %rdx
    shrq    $1, %rdx
    andq    %r9, %rdx
    subq    %rdx, %rax          /* x = x - ((x>>1) & m1) */

    movq    %rax, %rdx
    andq    %r10, %rdx           /* x & m2 */
    shrq    $2, %rax
    andq    %r10, %rax           /* (x>>2) & m2 */
    addq    %rdx, %rax

    movq    %rax, %rdx
    shrq    $4, %rdx
    addq    %rax, %rdx
    andq    %r11, %rdx

    movq    %rdx, %rax
    imulq   %rcx, %rax
    shrq    $56, %rax

    movq    %rax, (%r8)
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rdi
    jnz     .Lscalar

.Ldone:
    ret

    .section .note.GNU-stack,"",@progbits
