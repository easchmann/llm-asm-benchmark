.globl popcount
popcount:
    test %rdi, %rdi
    jz .Ldone

.Lloop:
    movq (%rsi), %r8
    popcnt %r8, %r8
    movq %r8, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lloop

.Ldone:
    ret
