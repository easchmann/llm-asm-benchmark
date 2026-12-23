    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8,  %rbx          # y
    movq    %r9,  %rbp          # tmp

    # initialize y[0..n-1] = 0.0
    movq    %r13, %rcx
    movq    %rbx, %rdi
    xorl    %eax, %eax
    rep stosq

    # first loop: tmp[i] = sum_j A[i*n+j] * x[j]
    xorl    %r8d, %r8d          # i = 0
    movq    %r14, %r10          # row = A
.Ltmp_outer:
    cmpq    %r12, %r8
    jge     .Ltmp_done

    xorpd   %xmm0, %xmm0        # sum = 0.0
    xorl    %r9d, %r9d          # j = 0
.Ltmp_inner:
    cmpq    %r13, %r9
    jge     .Ltmp_store

    movsd   (%r10,%r9,8), %xmm1 # A[i][j]
    movsd   (%r15,%r9,8), %xmm2 # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .Ltmp_inner

.Ltmp_store:
    movsd   %xmm0, (%rbp,%r8,8) # tmp[i] = sum
    incq    %r8
    leaq    (%r10,%r13,8), %r10 # row += n
    jmp     .Ltmp_outer
.Ltmp_done:

    # second loop: y[j] += sum_i A[i*n+j] * tmp[i]
    xorl    %r8d, %r8d          # i = 0
    movq    %r14, %r10          # row = A
.Ly_outer:
    cmpq    %r12, %r8
    jge     .Ly_done

    movsd   (%rbp,%r8,8), %xmm2 # tmp[i]
    xorl    %r9d, %r9d          # j = 0
.Ly_inner:
    cmpq    %r13, %r9
    jge     .Ly_next

    movsd   (%rbx,%r9,8), %xmm0 # y[j]
    movsd   (%r10,%r9,8), %xmm1 # A[i][j]
    mulsd   %xmm2, %xmm1        # A[i][j] * tmp[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%r9,8) # y[j] += ...

    incq    %r9
    jmp     .Ly_inner

.Ly_next:
    incq    %r8
    leaq    (%r10,%r13,8), %r10 # row += n
    jmp     .Ly_outer
.Ly_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
