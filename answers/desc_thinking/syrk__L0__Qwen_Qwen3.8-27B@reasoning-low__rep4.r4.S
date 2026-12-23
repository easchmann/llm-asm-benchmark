.code64
.globl syrk
.type syrk, @function

syrk:
    # System V ABI:
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = m
    movq %rdx, %r14      # r14 = C
    movq %rcx, %r15      # r15 = A
    # xmm0 = alpha, xmm1 = beta (kept in original registers)

    xorq %rax, %rax      # i = 0

.i_loop:
    cmpq %r12, %rax
    jge .done

    # r8 = &C[i*n]
    movq %rax, %rdx
    imulq %r12, %rdx
    leaq (%r14, %rdx, 8), %r8

    # r9 = &A[i*m]
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r15, %rcx, 8), %r9

    xorq %rbx, %rbx      # j = 0

.j_loop:
    cmpq %rax, %rbx
    jg .next_i

    # r10 = &A[j*m]
    movq %rbx, %rcx
    imulq %r13, %rcx
    leaq (%r15, %rcx, 8), %r10

    # Dot product of row i (r9) and row j (r10), length m
    # Accumulate in xmm4
    xorpd %xmm4, %xmm4
    xorq %rcx, %rcx

    # Vector part: 2 doubles per iteration
    movq %r13, %r11
    shrq $1, %r11        # r11 = m/2

.vec_loop:
    testq %r11, %r11
    jz .vec_done
    movupd (%r9, %rcx), %xmm2
    mulpd (%r10, %rcx), %xmm2
    addpd %xmm2, %xmm4
    addq $16, %rcx
    decq %r11
    jmp .vec_loop

.vec_done:
    # Scalar tail (if m is odd)
    movq %r13, %r11
    andq $1, %r11
    testq %r11, %r11
    jz .dot_result

.tail_loop:
    decq %r11
    movsd (%r9, %rcx), %xmm2
    mulsd (%r10, %rcx), %xmm2
    addsd %xmm2, %xmm4
    addq $8, %rcx
    testq %r11, %r11
    jnz .tail_loop

.dot_result:
    # Horizontal sum: xmm4 = [a, b] -> a+b
    movapd %xmm4, %xmm5
    unpckhpd %xmm4, %xmm5     # xmm5 = [b, b]
    addsd %xmm5, %xmm4        # xmm4[0] = a + b

    # C[i][j] = beta * C[i][j] + alpha * dot
    leaq (%r8, %rbx, 8), %r11
    movsd (%r11), %xmm3
    mulsd %xmm1, %xmm3       # xmm3 = beta * C[i][j]
    mulsd %xmm0, %xmm4       # xmm4 = alpha * dot
    addsd %xmm4, %xmm3       # xmm3 = beta*C[i][j] + alpha*dot
    movsd %xmm3, (%r11)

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
