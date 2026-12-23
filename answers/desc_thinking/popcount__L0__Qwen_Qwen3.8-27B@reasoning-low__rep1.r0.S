    .text
    .globl popcount
    .type popcount, @function
    .size popcount, .-popcount

popcount:
    # System V calling convention:
    #   %rdi = n
    #   %rsi = a (const unsigned long *)
    #   %rdx = counts (long *)
    test %rdi, %rdi
    jle  .Ldone

    mov    %rdi, %rcx          # loop counter

.Lloop:
    mov    (%rsi), %rax
    popcnt %rax, %rax
    mov    %rax, (%rdx)
    add    $8, %rsi
    add    $8, %rdx
    dec    %rcx
    jne    .Lloop

.Ldone:
    ret
