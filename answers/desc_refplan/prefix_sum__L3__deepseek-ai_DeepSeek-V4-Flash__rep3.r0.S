.globl prefix_sum
prefix_sum:
    xor %rax, %rax          # rax = running sum = 0
    xor %rcx, %rcx          # i = 0

1:
    cmp %rdi, %rcx          # compare i with n
    jge 2f                  # if i >= n, exit
    mov (%rsi,%rcx,8), %r8  # r8 = a[i]
    add %r8, %rax           # running sum += a[i]
    mov %rax, (%rdx,%rcx,8) # out[i] = running sum
    inc %rcx                # i++
    jmp 1b

2:
    ret
