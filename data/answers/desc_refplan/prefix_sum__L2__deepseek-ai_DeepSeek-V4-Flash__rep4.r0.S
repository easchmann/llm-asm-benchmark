.globl prefix_sum
prefix_sum:
    xorl %eax, %eax          # rax = 0 (running sum)
    xorl %ecx, %ecx          # rcx = 0 (index i)

.Lloop:
    cmpq %rdi, %rcx          # i < n ?
    jge .Ldone               # if i >= n, exit

    movq (%rsi,%rcx,8), %r8  # load a[i]
    addq %r8, %rax           # rax += a[i]
    movq %rax, (%rdx,%rcx,8) # store to out[i]

    incq %rcx                # i++
    jmp .Lloop

.Ldone:
    ret
