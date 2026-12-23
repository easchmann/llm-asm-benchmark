.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorl %eax, %eax          # sum = 0
    xorl %ecx, %ecx          # i = 0
.Lloop:
    cmpq %rdi, %rcx          # while (i < n)
    jge .Ldone
    movq (%rsi,%rcx,8), %r8  # load a[i]
    addq %r8, %rax           # sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = sum
    incq %rcx
    jmp .Lloop
.Ldone:
    ret
.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
