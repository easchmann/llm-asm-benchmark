.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    xorl %eax, %eax          # rax = 0 (running sum)
    xorl %ecx, %ecx          # rcx = 0 (index i)

.Lloop:
    cmpq %rdi, %rcx          # if (i >= n) done
    jge .Ldone

    movq (%rsi,%rcx,8), %r8  # load a[i]
    addq %r8, %rax            # s += a[i]
    movq %rax, (%rdx,%rcx,8)  # out[i] = s

    incq %rcx                 # i++
    jmp .Lloop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
