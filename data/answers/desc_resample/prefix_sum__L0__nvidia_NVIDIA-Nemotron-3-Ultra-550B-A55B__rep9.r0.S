.section .text
.global prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)

    movq    %rdi, %rcx          # copy n to rcx for loop counter
    xorq    %rax, %rax          # rax = running sum = 0
    testq   %rcx, %rcx
    jle     .Lend               # n >= 1 per spec, but guard anyway

.Lloop:
    addq    (%rsi), %rax        # rax += a[i]
    movq    %rax, (%rdx)        # out[i] = rax
    addq    $8, %rsi            # advance a pointer
    addq    $8, %rdx            # advance out pointer
    decq    %rcx
    jne     .Lloop

.Lend:
    ret

.size prefix_sum, .-prefix_sum
