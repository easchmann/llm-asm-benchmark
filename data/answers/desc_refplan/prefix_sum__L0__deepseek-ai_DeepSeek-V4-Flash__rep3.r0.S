.globl prefix_sum
prefix_sum:
    xorl %eax, %eax          # running sum = 0
    xorl %ecx, %ecx          # i = 0
.Lloop:
    cmpq %rdi, %rcx          # if i >= n, exit
    jge .Ldone
    movq (%rsi,%rcx,8), %r8  # load a[i]
    addq %r8, %rax           # sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = sum
    incq %rcx                # i++
    jmp .Lloop
.Ldone:
    ret
