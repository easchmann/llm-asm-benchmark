.globl prefix_sum
prefix_sum:
    # Inputs: rdi = n, rsi = a, rdx = out
    # n >= 1

    xor %eax, %eax          # total = 0
    mov %rdi, %rcx          # loop counter = n
.Lloop:
    test %rcx, %rcx
    jz .Ldone
    mov (%rsi), %r8         # load a[i]
    add %r8, %rax           # total += a[i]
    mov %rax, (%rdx)        # out[i] = total
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jmp .Lloop
.Ldone:
    ret
