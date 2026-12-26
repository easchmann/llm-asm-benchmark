    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl %eax, %eax          # rax = 0 (running sum)
    xorl %ecx, %ecx          # rcx = 0 (index i)

loop:
    cmpq %rdi, %rcx          # i >= n?
    jge done                 # yes, exit

    movq (%rsi,%rcx,8), %r8  # load a[i]
    addq %r8, %rax           # running sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = running sum

    incq %rcx                # i++
    jmp loop

done:
    ret
    .size prefix_sum, .-prefix_sum
