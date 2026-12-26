.globl trmv
.text

trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %rbx          # L base
    movq %rdx, %r12          # x base
    movq %rcx, %r13          # y base

    # row_stride = n * 8
    movq %rbp, %r14
    shlq $3, %r14

    xorq %r8, %r8            # i = 0

.outer_loop:
    cmpq %rbp, %r8
    jge .done

    # r9 = L + i*row_stride
    movq %r8, %r10
    imulq %r14, %r10
    leaq (%rbx,%r10), %r9

    # length = i+1
    leaq 1(%r8), %rcx

    xorq %r15, %r15          # j = 0
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0

.tail_loop:
    cmpq %rcx, %r15
    jge .store

    movsd (%r12,%r15,8), %xmm1
    movsd (%r9,%r15,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r15
    jmp .tail_loop

.store:
    movsd %xmm0, (%r13,%r8,8)

    incq %r8
    jmp .outer_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
