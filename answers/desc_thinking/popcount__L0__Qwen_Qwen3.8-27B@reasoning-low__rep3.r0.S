    .globl popcount
    .type popcount, @function
    .size popcount, . - popcount

popcount:
    # rdi = n
    # rsi = a (input array of unsigned long)
    # rdx = counts (output array of long)
    # rcx is caller-saved, safe to clobber

    # Main loop: process 4 elements at a time
    movq  %rdi, %rcx
    shrq  $2, %rcx              # rcx = n / 4
    je    .Lskip_main

.Lmain_loop:
    movq  (%rsi), %rax
    popcnt %rax, %rax
    movq  %rax, (%rdx)

    movq  8(%rsi), %rax
    popcnt %rax, %rax
    movq  %rax, 8(%rdx)

    movq  16(%rsi), %rax
    popcnt %rax, %rax
    movq  %rax, 16(%rdx)

    movq  24(%rsi), %rax
    popcnt %rax, %rax
    movq  %rax, 24(%rdx)

    addq  $32, %rsi
    addq  $32, %rdx
    decq  %rcx
    jnz   .Lmain_loop

.Lskip_main:
    # Remainder loop: process n % 4 elements
    movq  %rdi, %rcx
    andq  $3, %rcx              # rcx = n % 4
    je    .Ldone

.Lrem_loop:
    movq  (%rsi), %rax
    popcnt %rax, %rax
    movq  %rax, (%rdx)
    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rcx
    jnz   .Lrem_loop

.Ldone:
    ret
