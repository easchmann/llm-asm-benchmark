.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)

    xorl    %eax, %eax        # rax = running sum = 0
    xorl    %ecx, %ecx        # rcx = index i = 0

    testq   %rdi, %rdi        # check if n == 0 (though spec says n >= 1)
    jle     .Ldone

.Lloop:
    addq    (%rsi,%rcx,8), %rax   # rax += a[i]
    movq    %rax, (%rdx,%rcx,8)   # out[i] = rax
    incq    %rcx                  # i++
    cmpq    %rdi, %rcx            # compare i with n
    jne     .Lloop                # loop if i < n

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
