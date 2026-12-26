.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* System V AMD64 ABI:
     * rdi = n (long)
     * rsi = a (const long*)
     * rdx = out (long*)
     *
     * Use:
     * rax = running sum (accumulator)
     * rcx = loop index i
     * r8  = temporary for loaded element
     */
    xorq    %rax, %rax          # running sum = 0
    xorq    %rcx, %rcx          # i = 0

.Lloop:
    cmpq    %rdi, %rcx          # compare i with n
    jge     .Lend               # if i >= n, exit

    movq    (%rsi,%rcx,8), %r8  # load a[i]
    addq    %r8, %rax           # sum += a[i]
    movq    %rax, (%rdx,%rcx,8) # store out[i] = sum

    incq    %rcx                # i++
    jmp     .Lloop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
