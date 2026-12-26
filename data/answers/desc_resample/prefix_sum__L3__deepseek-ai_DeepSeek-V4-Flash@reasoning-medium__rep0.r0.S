.text
.globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl %eax, %eax           # sum = 0
    xorl %ecx, %ecx           # i = 0
    cmpq %rdi, %rcx
    jge  .Ldone               # if n <= 0 (shouldn't happen), skip
.Lloop:
    movq (%rsi,%rcx,8), %r8   # load a[i]
    addq %r8, %rax            # sum += a[i]
    movq %rax, (%rdx,%rcx,8)  # out[i] = sum
    incq %rcx                 # i++
    cmpq %rdi, %rcx
    jl   .Lloop
.Ldone:
    ret

.section .note.GNU-stack,"",@progbits
