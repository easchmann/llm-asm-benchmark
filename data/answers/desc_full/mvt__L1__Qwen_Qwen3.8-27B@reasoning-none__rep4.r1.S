    .file   "mvt.S"
    .globl  mvt
    .type   mvt, @function

mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r15        # r15 = x1
    movq    %rdx, %r13        # r13 = x2
    movq    %rcx, %r12        # r12 = y_1
    # r8 = y_2
    # r9 = A

    testq   %r14, %r14
    jle     .Lmvt_done

    xorq    %r11, %r11        # i = 0

.Lmvt_outer:
    cmpq    %r11, %r14
    jge     .Lmvt_done

    # Row: x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
    movq    %r14, %r10
    imulq   %r11, %r10        # r10 = i * n
    leaq    (%r9, %r10, 8), %rax  # rax = &A[i*n] (multiply by 8 for bytes)

    xorpd   %xmm0, %xmm0      # sum = 0.0
    xorq    %rcx, %rcx        # j = 0

.Lmvt_row_inner:
    cmpq    %r14, %rcx
    jge     .Lmvt_row_add

    # A[i*n + j] is at rax + j*8
    movsd   (%rax, %rcx, 8), %xmm1
    # y_1[j] is at r12 + j*8
    movsd   (%r12, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lmvt_row_inner

.Lmvt_row_add:
    leaq    (%r15, %r11, 8), %rax   # &x1[i]
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    # Column: x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]
    xorpd   %xmm0, %xmm0      # sum = 0.0
    xorq    %rcx, %rcx        # j = 0

.Lmvt_col_inner:
    cmpq    %r14, %rcx
    jge     .Lmvt_col_add

    # A[j*n + i] = A base + j*n*8 + i*8
    movq    %r14, %rbx
    imulq   %rcx, %rbx        # rbx = j * n
    leaq    (%r9, %rbx, 8), %rax  # rax = &A[j*n]
    leaq    (%rax, %r11, 8), %rax  # rax = &A[j*n + i]
    movsd   (%rax), %xmm1

    # y_2[j]
    movsd   (%r8, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lmvt_col_inner

.Lmvt_col_add:
    leaq    (%r13, %r11, 8), %rax   # &x2[i]
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    incq    %r11
    jmp     .Lmvt_outer

.Lmvt_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mvt, .-mvt
