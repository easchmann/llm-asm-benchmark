.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* 
     * rdi = n (count)
     * rsi = a (input array)
     * rdx = out (output array)
     * 
     * rax = running sum (return register, caller-saved)
     * rcx = loop index i (caller-saved)
     */
    xor     %rax, %rax        # sum = 0
    xor     %rcx, %rcx        # i = 0

.Lloop:
    cmp     %rdi, %rcx        # compare i with n
    jge     .Lend             # if i >= n, exit loop

    add     (%rsi,%rcx,8), %rax   # sum += a[i]
    mov     %rax, (%rdx,%rcx,8)   # out[i] = sum

    inc     %rcx              # i++
    jmp     .Lloop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
