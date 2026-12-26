.text
.globl trmv
.type trmv, @function

trmv:
    # System V calling convention:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r15        # r15 = L
    movq    %rdx, %rbx        # rbx = x
    movq    %rcx, %r12        # r12 = y

    # Loop over each row i = 0 to n-1
    movq    $0, %r13          # i = 0

.Lrow_test:
    cmpq    %r14, %r13
    jge     .Ldone

    # For row i, compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

    # Compute base address of row i in L: L + i*n
    movq    %r13, %rax
    imulq   %r14, %rax        # rax = i * n
    addq    %r15, %rax        # rax = &L[i*n]

    # Accumulate sum in xmm0
    xorps   %xmm0, %xmm0

    # Inner loop: j = 0 to i
    movq    $0, %rcx          # j = 0

.Linner:
    # Load L[i*n + j]
    movsd   (%rax,%rcx,8), %xmm1
    # Load x[j]
    movsd   (%rbx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r13, %rcx
    jle     .Linner

    # Store y[i]
    movsd   %xmm0, (%r12,%r13,8)

    incq    %r13
    jmp     .Lrow_test

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
