    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # arguments:
    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y

    movq    %rdi, %r10      # r10 = n
    movq    %rsi, %r11      # r11 = L
    movq    %rdx, %r12      # r12 = x
    movq    %rcx, %r13      # r13 = y

    # Loop over i from 0 to n-1
    # %r14 = i

    xorl    %r14d, %r14d    # i = 0

.trmv_outer:
    cmpq    %r14, %r10
    jge     .trmv_done

    # Compute y[i]
    # L row i starts at L + i*n
    movq    %r14, %rax
    imulq   %r10, %rax      # rax = i * n
    leaq    (%r11, %rax, 1), %rax   # rax = &L[i*n]  (pointer to row i of L)

    # x pointer
    movq    %r12, %rdx      # rdx = x (copy)

    # y[i] address
    leaq    (%r13, %r14, 8), %rdi   # rdi = &y[i]

    # Compute dot product of row i of L (length i+1) with x (first i+1 elements)
    # sum = 0
    movsd   $0.0, %xmm0     # xmm0 = 0.0 (accumulator)

    movq    %r14, %rcx      # rcx = i
    leaq    1(%rcx), %rcx   # rcx = i + 1 (number of terms)

    # Inner loop: j = 0 to i
    xorl    %r9d, %r9d      # j = 0

.trmv_inner:
    cmpq    %r9, %rcx
    jge     .trmv_inner_done

    # load L[i*n + j]
    movsd   (%rax, %r9, 8), %xmm1
    # load x[j]
    movsd   (%rdx, %r9, 8), %xmm2
    # xmm0 += xmm1 * xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    jmp     .trmv_inner

.trmv_inner_done:
    # Store y[i] = xmm0
    movsd   %xmm0, (%rdi)

    incq    %r14            # i++
    jmp     .trmv_outer

.trmv_done:
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
