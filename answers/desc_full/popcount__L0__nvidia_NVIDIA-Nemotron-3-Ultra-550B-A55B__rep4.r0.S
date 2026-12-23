.text
.globl popcount
.type popcount, @function
popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # System V AMD64 ABI: RDI = n, RSI = a, RDX = counts
    mov     %rdi, %rcx            # copy n to loop counter
    test    %rcx, %rcx
    jle     .Lend                 # if n <= 0, return (n >= 1 per spec)

.Lloop:
    mov     (%rsi), %rax          # load 64-bit element from a
    popcnt  %rax, %rax            # population count (hardware instruction)
    mov     %rax, (%rdx)          # store result to counts
    add     $8, %rsi              # advance a pointer
    add     $8, %rdx              # advance counts pointer
    dec     %rcx                  # decrement counter
    jne     .Lloop                # loop until counter reaches zero

.Lend:
    ret
.size popcount, .-popcount
