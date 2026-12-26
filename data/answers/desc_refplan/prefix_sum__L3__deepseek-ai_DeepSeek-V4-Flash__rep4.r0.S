.globl prefix_sum
prefix_sum:
    xor %rax, %rax          # running sum = 0
    xor %rcx, %rcx          # index i = 0
.Lloop:
    cmp %rdi, %rcx          # i >= n?
    jge .Ldone
    mov (%rsi,%rcx,8), %r8  # load a[i]
    add %r8, %rax           # add to sum
    mov %rax, (%rdx,%rcx,8) # store to out[i]
    inc %rcx
    jmp .Lloop
.Ldone:
    ret
