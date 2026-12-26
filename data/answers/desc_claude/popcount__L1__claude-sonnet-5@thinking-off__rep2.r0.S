.globl popcount
.type popcount, @function

popcount:
    /* rdi = n, rsi = a, rdx = counts */
    xor     %rcx, %rcx        /* index i = 0 */

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone

    movq    (%rsi, %rcx, 8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx, %rcx, 8)

    inc     %rcx
    jmp     .Lloop

.Ldone:
    ret

.size popcount, .-popcount
