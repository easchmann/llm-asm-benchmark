.text
.globl popcount
.type popcount, @function

popcount:
    # %rdi: n
    # %rsi: a
    # %rdx: counts

    # Loop through the array
    .Lpopcount_loop:
    cmpq    $0, %rdi
    jle     .Lpopcount_end

    # Load 64-bit unsigned long
    movq    (%rsi), %rax

    # Population count
    popcntq %rax, %rax

    # Store result
    movq    %rax, (%rdx)

    # Advance pointers
    addq    $8, %rsi
    addq    $8, %rdx

    # Decrement count
    subq    $1, %rdi

    jmp     .Lpopcount_loop

    .Lpopcount_end:
    ret

.size popcount, .-popcount
