.globl prefix_sum
prefix_sum:
    xorl %eax, %eax          # rax = 0
    xorl %ecx, %ecx          # rcx = 0 (index i)
loop:
    cmpq %rdi, %rcx          # if i >= n
    jge .done                # done
    movq (%rsi,%rcx,8), %r8  # r8 = a[i]
    addq %r8, %rax           # rax += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = rax
    incq %rcx                # i++
    jmp loop
.done:
    ret
