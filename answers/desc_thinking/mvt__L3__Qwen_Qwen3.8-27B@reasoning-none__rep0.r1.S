# mvt: void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# Computes:
#   x1 += A * y_1
#   x2 += A^T * y_2
#
# A is n x n row-major.

    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    testq   %rdi, %rdi
    je      .Lmvt_done

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8,  %rbx      # rbx = y_2
    movq    %r9,  %r11      # r11 = A

    xorq    %rax, %rax      # i = 0

.Lmvt_outer:
    cmpq    %r12, %rax
    jge     .Lmvt_outer_done

    # i = %rax
    # Compute x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y1[j]
    leaq    (%r11, %rax, 8), %r10
    imulq   %r12, %r10
    leaq    (%r11, %r10, 8), %r10    # r10 = &A[i][0]

    xorps   %xmm0, %xmm0
    xorq    %rcx, %rcx               # j = 0

.Lmvt_inner_x1:
    cmpq    %r12, %rcx
    jge     .Lmvt_inner_x1_done
    movsd   (%r10, %rcx, 8), %xmm1
    movsd   (%r15, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lmvt_inner_x1

.Lmvt_inner_x1_done:
    leaq    (%r13, %rax, 8), %r10
    movsd   (%r10), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)

    # Compute x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y2[j]
    xorps   %xmm0, %xmm0
    xorq    %rcx, %rcx               # j = 0

.Lmvt_inner_x2:
    cmpq    %r12, %rcx
    jge     .Lmvt_inner_x2_done

    # A[j*n + i]: address = A + (j*n + i)*8
    # j*n + i = rcx * r12 + rax
    movq    %rcx, %r10
    imulq   %r12, %r10
    addq    %rax, %r10
    leaq    (%r11, %r10, 8), %r10

    movsd   (%r10), %xmm1
    movsd   (%rbx, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lmvt_inner_x2

.Lmvt_inner_x2_done:
    leaq    (%r14, %rax, 8), %r10
    movsd   (%r10), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)

    incq    %rax
    jmp     .Lmvt_outer

.Lmvt_outer_done:
.Lmvt_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
