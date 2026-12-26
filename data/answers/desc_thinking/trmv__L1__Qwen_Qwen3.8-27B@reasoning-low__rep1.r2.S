.text
.globl trmv
.type trmv, @function
.size trmv, .-trmv

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %rbx        # rbx = L
    movq    %rdx, %r12        # r12 = x
    movq    %rcx, %r13        # r13 = y

    xorl    %r15d, %r15d      # r15 = i = 0
.Lrow_loop:
    cmpq    %r14, %r15
    jge     .Ldone

    # Compute pointer to start of row i: L + i*n*8
    imulq   %r14, %r15, %r16
    leaq    (%rbx, %r16, 8), %r16   # r16 = &L[i*n]

    movq    %r12, %r11        # r11 = x pointer

    # chunks = (i+1) / 2
    leal    1(%r15), %ecx
    shrl    $1, %ecx

    xorps   %xmm0, %xmm0      # accumulator = 0

    # Main body: process 2 doubles at a time
    testl   %ecx, %ecx
    jz      .Ltail_check
.Lmain_loop:
    movupd  (%r16), %xmm1     # xmm1 = L[i][j], L[i][j+1]
    mulpd   (%r11), %xmm1     # xmm1 *= x[j], x[j+1]
    addpd   %xmm1, %xmm0      # xmm0 += xmm1
    addq    $16, %r16
    addq    $16, %r11
    decl    %ecx
    jnz     .Lmain_loop

.Ltail_check:
    # tail = (i+1) % 2
    leal    1(%r15), %eax
    andl    $1, %eax
    testl   %eax, %eax
    jz      .Lhoriz_sum

.Ltail_loop:
    movsd   (%r16), %xmm1     # xmm1 = L[i][j]
    mulsd   (%r11), %xmm1     # xmm1 *= x[j]
    addsd   %xmm1, %xmm0      # xmm0[0] += xmm1[0]
    addq    $8, %r16
    addq    $8, %r11
    decl    %eax
    jnz     .Ltail_loop

.Lhoriz_sum:
    # Horizontal sum of xmm0 = [a, b] -> a+b
    movhlps %xmm0, %xmm1      # xmm1 = [b, b]
    addsd   %xmm1, %xmm0      # xmm0[0] = a+b

    # Store y[i]
    movsd   %xmm0, (%r13, %r15, 8)

    incq    %r15
    jmp     .Lrow_loop

.Ldone:
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
