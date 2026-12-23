.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    xor %eax, %eax          # sum = 0
.Lloop:
    test %rdi, %rdi
    jz .Ldone
    mov (%rsi), %r8         # load a[i]
    add %r8, %rax           # sum += a[i]
    mov %rax, (%rdx)        # out[i] = sum
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .Lloop
.Ldone:
    ret
.size prefix_sum, .-prefix_sum
