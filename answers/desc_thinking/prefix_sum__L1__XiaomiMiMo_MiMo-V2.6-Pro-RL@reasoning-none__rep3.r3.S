    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out);
#
# Register usage:
#   rdi = n
#   rsi = a
#   rdx = out
#   rcx = loop counter (remaining elements)
#   rax = running sum s
#
# Straightforward scalar implementation: prefix sum is inherently serial,
# so we just iterate with a simple loop.

prefix_sum:
    xorq    %rax, %rax              # s = 0
    movq    %rdi, %rcx              # rcx = n

.Lloop:
    addq    (%rsi), %rax            # s += a[i]
    movq    %rax, (%rdx)            # out[i] = s
    addq    $8, %rsi                # a++
    addq    $8, %rdx                # out++
    decq    %rcx                    # n--
    jnz     .Lloop

    ret

    .size prefix_sum, .-prefix_sum
