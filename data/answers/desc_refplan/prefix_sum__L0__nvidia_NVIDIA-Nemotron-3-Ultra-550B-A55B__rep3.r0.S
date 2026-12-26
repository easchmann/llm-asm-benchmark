.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n (count)
    #   rsi = a (input array)
    #   rdx = out (output array)
    #
    # Returns: void

    xorq    %rax, %rax        # s = 0 (running sum)
    testq   %rdi, %rdi        # check n
    jle     .Lend             # if n <= 0, return (n >= 1 per spec, but safe)

.Lloop:
    addq    (%rsi), %rax      # s += a[i]
    movq    %rax, (%rdx)      # out[i] = s
    addq    $8, %rsi          # advance a pointer
    addq    $8, %rdx          # advance out pointer
    decq    %rdi              # decrement count
    jne     .Lloop            # loop while count != 0

.Lend:
    ret

.size prefix_sum, .-prefix_sum
