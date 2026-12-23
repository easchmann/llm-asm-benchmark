.text
.globl popcount
.type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    test %rdi, %rdi          # if n <= 0, return
    jle .Lend
.Lloop:
    movq (%rsi), %rax        # load a[i]
    popcnt %rax, %rax        # count bits
    movq %rax, (%rdx)        # store counts[i]
    addq $8, %rsi            # advance a pointer
    addq $8, %rdx            # advance counts pointer
    decq %rdi                # decrement n
    jnz .Lloop
.Lend:
    ret
.size popcount, .-popcount
