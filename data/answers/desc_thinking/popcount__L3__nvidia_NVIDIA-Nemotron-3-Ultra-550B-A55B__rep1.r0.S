.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (long), RSI = a (const unsigned long*), RDX = counts (long*)
    testq   %rdi, %rdi
    jle     .Lend

    movq    %rdi, %rcx
    shrq    $2, %rcx          # rcx = n / 4
    je      .Lremainder

.Lquad_loop:
    popcnt  (%rsi), %rax
    movq    %rax, (%rdx)
    popcnt  8(%rsi), %rax
    movq    %rax, 8(%rdx)
    popcnt  16(%rsi), %rax
    movq    %rax, 16(%rdx)
    popcnt  24(%rsi), %rax
    movq    %rax, 24(%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lquad_loop

.Lremainder:
    andq    $3, %rdi          # rdi = n % 4
    je      .Lend

.Lscalar_loop:
    popcnt  (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Lend:
    ret
.size popcount, .-popcount
