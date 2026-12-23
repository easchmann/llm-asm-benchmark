# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
# n >= 1

    .text
    .globl prefix_sum
prefix_sum:
    xorq %rax, %rax          # running sum = 0
.Lloop:
    addq (%rsi), %rax        # sum += a[i]
    movq %rax, (%rdx)        # out[i] = sum
    addq $8, %rsi            # advance a pointer
    addq $8, %rdx            # advance out pointer
    decq %rdi                # decrement counter
    jnz .Lloop
    ret
.size prefix_sum, . - prefix_sum
