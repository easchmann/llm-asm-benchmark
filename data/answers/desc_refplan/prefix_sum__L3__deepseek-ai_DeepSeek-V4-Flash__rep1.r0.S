.globl prefix_sum

prefix_sum:
    xor %rax, %rax          # running sum = 0
    xor %rcx, %rcx          # i = 0

.Lloop:
    cmp %rdi, %rcx          # if i >= n, exit
    jge .Ldone

    mov (%rsi,%rcx,8), %r8  # load a[i]
    add %r8, %rax           # sum += a[i]
    mov %rax, (%rdx,%rcx,8) # out[i] = sum

    inc %rcx                # i++
    jmp .Lloop

.Ldone:
    ret
