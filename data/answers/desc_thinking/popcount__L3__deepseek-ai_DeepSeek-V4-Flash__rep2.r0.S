/* popcount: count set bits for each 64-bit element */
    .text
    .globl popcount
    .type popcount, @function
popcount:
    /* System V ABI:
       rdi = n
       rsi = a
       rdx = counts
    */
    xor %ecx, %ecx               /* i = 0 */
loop:
    /* load a[i] */
    mov (%rsi, %rcx, 8), %rax

    /* popcount using popcnt instruction */
    popcnt %rax, %r8

    /* store result */
    mov %r8, (%rdx, %rcx, 8)

    /* increment and compare */
    inc %rcx
    cmp %rdi, %rcx
    jl loop

    ret
.size popcount, .-popcount
