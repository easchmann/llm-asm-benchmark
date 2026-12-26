    .globl spmv
    .type spmv, @function
    .text

spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %r13      # r13 = rowptr
    movq    %rcx, %r14      # r14 = col
    movq    %r8,  %r15      # r15 = val
    movq    %r9,  %rbx      # rbx = x
    movq    %r10, %rbp      # rbp = y

    testq   %r12, %r12
    jle     .Ldone

.Lrow_loop:
    movq    (%r13), %r11            # r11 = rowptr[i] (start)
    movq    8(%r13), %rax           # rax = rowptr[i+1] (end)
    xorpd   %xmm0, %xmm0            # accumulator = 0.0

.Linner:
    cmpq    %rax, %r11
    jge     .Linner_done
    movq    (%r14,%r11,8), %rcx     # rcx = col[r11]
    movsd   (%rbx,%rcx,8), %xmm1    # xmm1 = x[col[r11]]
    mulsd   (%r15,%r11,8), %xmm1    # xmm1 = val[r11] * xmm1
    addsd   %xmm1, %xmm0            # xmm0 += xmm1
    incq    %r11
    jmp     .Linner

.Linner_done:
    movsd   %xmm0, (%rbp)           # y[i] = accumulator
    addq    $8, %r13                # rowptr++
    addq    $8, %rbp                # y++
    decq    %r12                    # nrows--
    jnz     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
