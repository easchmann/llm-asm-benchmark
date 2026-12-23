    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V: rdi = n, rsi = L, rdx = x, rcx = y
    # We'll use r8 for i, r9 for j, and vector registers.

    pushq %rbx
    pushq %rbp
    movq %rdi, %rbp           # n in rbp (callee-saved)

    xorq %r8, %r8             # i = 0
outer_loop:
    cmpq %rbp, %r8
    jge done

    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx,%r8,8)

    # inner loop j = 0..i
    xorq %r9, %r9
inner_loop:
    cmpq %r8, %r9
    jg inner_done

    # compute index: i*n + j  (i in r8, n in rbp, j in r9)
    movq %r8, %rax
    imulq %rbp, %rax
    addq %r9, %rax

    # load L[i*n + j] and x[j]
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%r9,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp inner_loop

inner_done:
    movsd %xmm0, (%rcx,%r8,8)

    incq %r8
    jmp outer_loop

done:
    popq %rbp
    popq %rbx
    ret
    .size trmv, .-trmv
