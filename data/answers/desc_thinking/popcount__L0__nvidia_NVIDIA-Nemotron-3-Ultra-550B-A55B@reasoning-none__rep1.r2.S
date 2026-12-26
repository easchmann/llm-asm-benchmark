.section .text
.global popcount
.type popcount, @function
popcount:
    # Arguments per System V AMD64 ABI:
    # %rdi = n (long)
    # %rsi = a (const unsigned long *)
    # %rdx = counts (long *)

    testq %rdi, %rdi
    jle .Lend

    # Process 4 elements per iteration (32 bytes)
    movq %rdi, %rcx
    shrq $2, %rcx          # rcx = n / 4
    jz .Ltail

.Lvector_loop:
    # Load and popcnt 4 consecutive 64-bit values
    popcnt (%rsi), %r8
    popcnt 8(%rsi), %r9
    popcnt 16(%rsi), %r10
    popcnt 24(%rsi), %r11

    # Store results
    movq %r8, (%rdx)
    movq %r9, 8(%rdx)
    movq %r10, 16(%rdx)
    movq %r11, 24(%rdx)

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx

    decq %rcx
    jnz .Lvector_loop

    # Handle remaining 0-3 elements
.Ltail:
    andq $3, %rdi
    jz .Lend

.Ltail_loop:
    popcnt (%rsi), %r8
    movq %r8, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Ltail_loop

.Lend:
    ret

.size popcount, .-popcount
