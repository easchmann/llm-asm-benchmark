.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments:
     *   rdi = n (number of elements)
     *   rsi = a (input array)
     *   rdx = out (output array)
     *
     * Registers used:
     *   rax = running sum (s)
     *   rcx = loop index (i)
     */

    xorq    %rax, %rax            # s = 0
    xorq    %rcx, %rcx            # i = 0

.Lloop:
    cmpq    %rdi, %rcx            # compare i with n
    jge     .Lend                 # if i >= n, exit loop

    addq    (%rsi,%rcx,8), %rax   # s += a[i]
    movq    %rax, (%rdx,%rcx,8)   # out[i] = s

    incq    %rcx                  # i++
    jmp     .Lloop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
