    .text
    .globl bicg
    .type bicg, @function
    .section .note.GNU-stack,"",@progbits

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx

    # Arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rbp+16]=r
    movq %r9, %r12         # r12 = p
    movq %rdi, %r13        # r13 = m
    movq %rsi, %r14        # r14 = n
    movq %rdx, %r15        # r15 = A
    # rcx = s, r8 = q (caller-saved but safe since no calls)
    movq 16(%rbp), %r9     # r9 = r (7th arg from stack)

    xorq %rax, %rax        # i = 0

.row_loop:
    cmpq %r14, %rax
    jge .done

    # Load r[i]
    movsd (%r9, %rax, 8), %xmm0      # xmm0 = r[i]

    # Initialize accumulator for q[i]
    xorpd %xmm1, %xmm1               # xmm1 = 0.0

    # rdx = &A[i*m]
    movq %r13, %rbx
    imulq %rax, %rbx                 # rbx = i * m
    leaq (%r15, %rbx, 8), %rdx      # rdx = &A[i*m]

    xorq %r10, %r10                  # j = 0

.inner_loop:
    cmpq %r13, %r10
    jge .inner_done

    # xmm2 = A[i*m + j]
    movsd (%rdx, %r10, 8), %xmm2

    # s[j] += A[i*m+j] * r[i]
    mulsd %xmm0, %xmm2               # xmm2 = A[i*m+j] * r[i]
    addsd (%rcx, %r10, 8), %xmm2    # xmm2 += s[j]
    movsd %xmm2, (%rcx, %r10, 8)    # s[j] = xmm2

    # acc += A[i*m+j] * p[j]
    mulsd (%r12, %r10, 8), %xmm2    # xmm2 = A[i*m+j] * p[j]
    addsd %xmm2, %xmm1              # xmm1 += xmm2

    incq %r10
    jmp .inner_loop

.inner_done:
    # Store q[i]
    movsd %xmm1, (%r8, %rax, 8)

    incq %rax
    jmp .row_loop

.done:
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

.size bicg, .-bicg
