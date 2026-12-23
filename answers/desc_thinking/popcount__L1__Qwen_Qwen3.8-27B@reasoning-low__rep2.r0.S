    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    # Compute number of full groups of 4
    movq   %rdi, %rcx
    shrq   $2, %rcx

    # Main loop: process 4 elements per iteration
.Lmain:
    movq   (%rsi), %r8
    movq   8(%rsi), %r9
    movq   16(%rsi), %r10
    movq   24(%rsi), %r11
    popcnt %r8, %r8
    popcnt %r9, %r9
    popcnt %r10, %r10
    popcnt %r11, %r11
    movq   %r8, (%rdx)
    movq   %r9, 8(%rdx)
    movq   %r10, 16(%rdx)
    movq   %r11, 24(%rdx)
    addq   $32, %rsi
    addq   $32, %rdx
    decq   %rcx
    jnz    .Lmain

    # Handle remaining 0-3 elements
    movq   %rdi, %rcx
    andq   $3, %rcx
    jz     .Ldone

.Ltail:
    movq   (%rsi), %r8
    popcnt %r8, %r8
    movq   %r8, (%rdx)
    addq   $8, %rsi
    addq   $8, %rdx
    decq   %rcx
    jnz    .Ltail

.Ldone:
    ret

    .size popcount, .-popcount
