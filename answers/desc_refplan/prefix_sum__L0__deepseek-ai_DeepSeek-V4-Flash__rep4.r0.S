.globl prefix_sum
prefix_sum:
    xorl %eax, %eax          # rax = 0 (running sum)
    testq %rdi, %rdi         # if n <= 0, return immediately (though n >= 1)
    jle .Ldone

    xorl %ecx, %ecx          # i = 0

.Lloop:
    addq (%rsi,%rcx,8), %rax # rax += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = rax
    incq %rcx                # i++
    cmpq %rdi, %rcx          # i < n ?
    jl .Lloop

.Ldone:
    ret
