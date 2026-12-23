# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V calling convention (x86-64):
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# The function computes:
#   x1 += A * y_1
#   x2 += A^T * y_2

    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    # %rdi = n -> %r12
    # %rsi = x1 -> %r13
    # %rdx = x2 -> %r14
    # %rcx = y_1 -> %r15
    # %r8  = y_2 -> %rbp
    # %r9  = A   -> stack

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # x1
    movq    %rdx, %r14      # x2
    movq    %rcx, %r15      # y_1
    movq    %r8, %rbp       # y_2
    movq    %r9, -8(%rsp)   # A saved on stack

    # First part: x1 += A * y_1
    # for i = 0; i < n; i++:
    #   x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]

    cmpq    $0, %r12
    jle     .Lx1_done

    movq    $0, %rax        # i = 0
    .Lx1_loop_start:
    # i = %rax
    # acc = 0
    xorpd   %xmm0, %xmm0

    # Pointer to A[i*n]
    movq    %rax, %rdx
    imulq   %r12, %rdx
    movq    -8(%rsp), %rdi  # A
    leaq    (%rdi, %rdx, 8), %rdi  # &A[i*n + 0]

    movq    $0, %rcx        # j = 0
    .Lx1_inner:
    # j = %rcx
    # A[i*n + j] is at (%rdi) + j*8, but rdi already points to A[i*n]
    # So A[i*n + j] is at (%rdi) + rcx*8

    movsd   (%rdi), %xmm1   # A[i*n + j]
    leaq    (%r15, %rcx, 8), %rdx  # &y_1[j]
    movsd   (%rdx), %xmm2   # y_1[j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rdi        # advance pointer to next A element
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lx1_inner

    # x1[i] += acc
    leaq    (%r13, %rax, 8), %rdx  # &x1[i]
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    incq    %rax
    cmpq    %r12, %rax
    jl      .Lx1_loop_start

    .Lx1_done:

    # Second part: x2 += A^T * y_2
    # for i = 0; i < n; i++:
    #   x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]

    cmpq    $0, %r12
    jle     .Lx2_done

    movq    $0, %rax        # i = 0
    .Lx2_loop_start:
    # i = %rax
    # acc = 0
    xorpd   %xmm0, %xmm0

    movq    $0, %rcx        # j = 0
    .Lx2_inner:
    # j = %rcx, i = %rax
    # index = j*n + i
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx      # rdx = j*n + i

    # load A[j*n+i]
    movq    -8(%rsp), %rdi  # A
    leaq    (%rdi, %rdx, 8), %rdi  # &A[j*n+i]
    movsd   (%rdi), %xmm1

    # load y_2[j]
    leaq    (%rbp, %rcx, 8), %rdi  # &y_2[j]
    movsd   (%rdi), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lx2_inner

    # x2[i] += acc
    leaq    (%r14, %rax, 8), %rdx  # &x2[i]
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    incq    %rax
    cmpq    %r12, %rax
    jl      .Lx2_loop_start

    .Lx2_done:

    # Restore and return
    addq    $8, %rsp        # remove saved A
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size mvt, .-mvt
