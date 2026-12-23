# prefix_sum: void prefix_sum(long n, const long *a, long *out)
# System V ABI:
#   rdi = n
#   rsi = a
#   rdx = out
#
# Computes inclusive prefix sum:
#   s = 0
#   for i in 0..n-1:
#       s += a[i]
#       out[i] = s

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Initialize sum to 0
    xorq %rax, %rax      # s = 0

    # Initialize index to 0
    xorq %rcx, %rcx      # i = 0

.loop:
    # if i >= n, exit
    cmpq %rcx, %rdi
    jge .done

    # Load a[i]
    movq (%rsi, %rcx, 8), %r8

    # s += a[i]
    addq %r8, %rax

    # out[i] = s
    movq %rax, (%rdx, %rcx, 8)

    # i++
    incq %rcx

    jmp .loop

.done:
    ret

    .size prefix_sum, .-prefix_sum
