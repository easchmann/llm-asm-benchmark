.globl prefix_sum

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %eax, %eax               # running sum = 0
    xor %ecx, %ecx               # index i = 0

1:  cmp %rdi, %rcx               # if i >= n, done
    jge 2f

    mov (%rsi,%rcx,8), %r8       # r8 = a[i]
    add %r8, %rax                # sum += a[i]
    mov %rax, (%rdx,%rcx,8)      # out[i] = sum

    inc %rcx
    jmp 1b

2:  ret
