    .globl popcount
    .type popcount, @function

popcount:
    # %rdi = n
    # %rsi = a (input array of unsigned long)
    # %rdx = counts (output array of long)

    test    %rdi, %rdi
    jle     .Ldone

.Lloop:
    mov     (%rsi), %rax
    popcnt  %rax, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
