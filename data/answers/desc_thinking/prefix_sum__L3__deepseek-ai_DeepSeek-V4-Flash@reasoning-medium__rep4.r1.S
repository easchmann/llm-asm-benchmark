.text
.globl prefix_sum
prefix_sum:
    xorq %rcx, %rcx          # carry = 0
.Lloop:
    movq (%rsi), %rax        # load a[i]
    addq %rax, %rcx          # carry += a[i]
    movq %rcx, (%rdx)        # out[i] = carry
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop
    ret
