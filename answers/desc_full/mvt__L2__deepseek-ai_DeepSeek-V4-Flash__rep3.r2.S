    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r10          # n
    movq    %r9, %r11           # A

    xorl    %r12d, %r12d        # i = 0

.Louter:
    cmpq    %r10, %r12
    jge     .Ldone

    # compute row offset = i*n (element units)
    movq    %r12, %rax
    imulq   %r10, %rax          # i*n
    leaq    (%r11, %rax, 8), %r13   # r13 = A + i*n*8

    vxorpd  %xmm0, %xmm0, %xmm0 # sum1 = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # sum2 = 0

    xorl    %r14d, %r14d        # j = 0

.Linner:
    cmpq    %r10, %r14
    jge     .Linner_done

    # A[i*n + j]
    movsd   (%r13,%r14,8), %xmm2     # A[i*n + j]
    movsd   (%rcx,%r14,8), %xmm3     # y_1[j]
    mulsd   %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    # A[j*n + i] = A + j*n*8 + i*8
    movq    %r14, %rax
    imulq   %r10, %rax          # j*n
    leaq    (%r11, %rax, 8), %rax   # A + j*n*8
    movq    %r12, %rbx
    leaq    (%rax,%rbx,8), %rax     # A + j*n*8 + i*8
    movsd   (%rax), %xmm2           # A[j*n + i]
    movsd   (%r8,%r14,8), %xmm3     # y_2[j]
    mulsd   %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    incq    %r14
    jmp     .Linner

.Linner_done:
    # x1[i] += sum1
    movsd   (%rsi,%r12,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    movsd   %xmm0, (%rsi,%r12,8)

    # x2[i] += sum2
    movsd   (%rdx,%r12,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    movsd   %xmm1, (%rdx,%r12,8)

    incq    %r12
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
