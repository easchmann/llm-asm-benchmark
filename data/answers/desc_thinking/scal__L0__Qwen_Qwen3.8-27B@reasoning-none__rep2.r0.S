    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # We need to scale x[i] by a for i in 0..n-1

    test rdi, rdi
    jle .Ldone

    # Load 'a' into xmm0
    movsd xmm1, xmm0

.Lloop:
    # Load x[i]
    movsd xmm2, 0(%rsi)
    # Multiply
    mulsd xmm2, xmm1
    # Store back
    movsd 0(%rsi), xmm2
    # Increment pointer
    addq $8, %rsi
    # Decrement counter
    decq %rdi
    jne .Lloop

.Ldone:
    ret
    .size scal, .-scal
