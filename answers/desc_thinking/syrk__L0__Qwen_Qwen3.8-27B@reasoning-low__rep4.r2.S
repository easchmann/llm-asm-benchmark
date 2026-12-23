.code64
.globl syrk
.type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m
    movq %rdx, %r14          # r14 = C
    movq %rcx, %r15          # r15 = A
    movsd %xmm0, %xmm2       # xmm2 = alpha
    movsd %xmm1, %xmm3       # xmm3 = beta

    xorq %rax, %rax          # i = 0

.i_loop:
    cmpq %r12, %rax
    jge .done

    # r8 = &C[i*n]
    movq %rax, %rcx
    imulq %r12, %rcx
    leaq (%r14, %rcx, 8), %r8

    # r9 = &A[i*m]
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r15, %rcx, 8), %r9

    xorq %rbx, %rbx          # j = 0

.j_loop:
    cmpq %rax, %rbx
    jg .next_i

    # r10 = &A[j*m]
    movq %rbx, %rcx
    imulq %r13, %rcx
    leaq (%r15, %rcx, 8), %r10

    # Dot product of A[i] (r9) and A[j] (r10), length m, using SSE2
    xorpd %xmm6, %xmm6
    xorq %rcx, %rcx

    movq %r13, %r11
    shrq $1, %r11            # r11 = m / 2

.dot_vec:
    testq %r11, %r11
    jz .dot_tail
    movupd (%r9, %rcx), %xmm0
    mulpd (%r10, %rcx), %xmm0
    addpd %xmm0, %xmm6
    addq $16, %rcx
    decq %r11
    jmp .dot_vec

.dot_tail:
    movq %r13, %r11
    andq $1, %r11
    testq %r11, %r11
    jz .dot_done

.dot_scalar:
    decq %r11
    movsd (%r9, %rcx), %xmm0
    mulsd (%r10, %rcx), %xmm0
    addsd %xmm0, %xmm6
    addq $8, %rcx
    testq %r11, %r11
    jnz .dot_scalar

.dot_done:
    # Horizontal sum: xmm6 = [a, b] -> a+b in low element
    movapd %xmm6, %xmm5
    shufpd $5, %xmm6, %xmm5   # xmm5 = [b, b]
    addsd %xmm5, %xmm6        # xmm6[0] = a + b

    # C[i][j] = beta * C[i][j] + alpha * dot
    leaq (%r8, %rbx, 8), %r11
    movsd (%r11), %xmm5
    mulsd %xmm3, %xmm5        # xmm5 = beta * C[i][j]
    mulsd %xmm2, %xmm6        # xmm6 = alpha * dot
    addsd %xmm6, %xmm5        # xmm5 = beta*C + alpha*dot
    movsd %xmm5, (%r11)

    incq %rbx
    jmp .j_loop

.next_i:
    incq %rax
    jmp .i_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size syrk, .-syrk
