.globl prefix_sum
prefix_sum:
    xorl %eax, %eax          # rax = 0 (running sum)
    xorl %ecx, %ecx          # i = 0

.Lloop:
    cmpq %rdi, %rcx          # compare i with n
    jge .Ldone               # if i >= n, exit

    movq (%rsi,%rcx,8), %r8  # r8 = a[i]
    addq %r8, %rax           # running sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = running sum

    incq %rcx                # i++
    jmp .Lloop

.Ldone:
    ret
