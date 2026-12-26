.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments:
     *   rdi = n (count)
     *   rsi = a (input array)
     *   rdx = out (output array)
     * Return: void
     * Clobbers: rax, rdi, rsi, rdx (all caller-saved)
     */

    xorq    %rax, %rax          # running sum = 0
    testq   %rdi, %rdi          # if n == 0, nothing to do (though spec says n >= 1)
    jz      .Ldone

.Loop:
    addq    (%rsi), %rax        # sum += a[i]
    movq    %rax, (%rdx)        # out[i] = sum
    addq    $8, %rsi            # advance input pointer
    addq    $8, %rdx            # advance output pointer
    decq    %rdi                # decrement count
    jnz     .Loop               # loop until count == 0

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
