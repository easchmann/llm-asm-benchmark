.text
.globl prefix_sum
prefix_sum:
    xorl %ecx, %ecx          # i = 0
    xorl %eax, %eax          # sum = 0
.Lloop:
    cmpq %rdi, %rcx          # while (i < n)
    jge .Ldone
    movq (%rsi,%rcx,8), %r10 # load a[i]
    addq %r10, %rax          # sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = sum
    incq %rcx
    jmp .Lloop
.Ldone:
    ret
