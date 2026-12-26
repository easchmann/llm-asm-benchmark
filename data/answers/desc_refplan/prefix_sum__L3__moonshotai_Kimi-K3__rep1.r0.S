# void prefix_sum(long n, const long *a, long *out)
#   rdi = n (number of elements, n >= 1)
#   rsi = a  (input array, n * 8 bytes)
#   rdx = out (output array, n * 8 bytes)
#
# out[i] = a[0] + a[1] + ... + a[i]   (inclusive prefix sum)
#
# Only caller-saved registers are used, so no prologue is needed.
# Because n >= 1, a do-while loop with no initial bounds test is correct.

    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # rax = running sum = 0
    xorl    %ecx, %ecx              # rcx = index i = 0
.Lloop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx              # loop while i < n
    jb      .Lloop
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
