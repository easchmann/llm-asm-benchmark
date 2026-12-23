.code64
.globl syrk
.type syrk, @function

syrk:
    # System V AMD64 ABI:
    #   rdi = n, rsi = m
    #   xmm0 = alpha, xmm1 = beta
    #   rdx = C, rcx = A

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = m
    movq %rdx, %r14      # r14 = C
    movq %rcx, %r15      # r15 = A
    # xmm0 = alpha, xmm1 = beta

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

    # Dot product of A[i,*] and A[j,*] (length m), accumulate in xmm4
    xorpd %xmm4, %xmm4
    xorq %r11, %r11      # r11 = byte offset within the row

    # Vector part: process 2 doubles per iteration
    movq %r13, %rcx
    shrq $1, %rcx        # rcx = m/2

.vec:
    testq %rcx, %rcx
    jz .vec_end
    movupd (%r9, %r11), %xmm2
    mulpd (%r10, %r11), %xmm2
    addpd %xmm2, %xmm4
    addq $16, %r11
    decq %rcx
    jmp .vec

.vec_end:
    # Scalar tail for odd m
    movq %r13, %rcx
    andq $1, %rcx
    testq %rcx, %rcx
    jz .hsum
    movsd (%r9, %r11), %xmm2
    mulsd (%r10, %r11), %xmm2
    addsd %xmm2, %xmm4

.hsum:
    # Horizontal sum: xmm4 = [a, b] -> a+b
    movapd %xmm4, %xmm5
    unpckhpd %xmm4, %xmm5
    addsd %xmm5, %xmm4

    # C[i*n+j] = beta * C[i*n+j] + alpha * dot
    leaq (%r8, %rbx, 8), %r11
    movsd (%r11), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm3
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
