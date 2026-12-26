.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, rdx=alpha (low 8 bytes), rcx=A, r8=B
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha in a callee-saved register as double
    movsd   %xmm0, -8(%rbp)
    movsd   -8(%rbp), %xmm0

    # r9 = m, r10 = n, r11 = A, r12 = B
    movq    %rdi, %r9
    movq    %rsi, %r10
    movq    %rcx, %r11
    movq    %r8,  %r12

    # Loop over columns of B (j)
    xorl    %r13d, %r13d            # j = 0
.Lcol_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    # Column start pointer: B + j*8
    leaq    (%r12,%r13,8), %r14     # r14 = column base

    # Loop over rows i
    xorl    %r15d, %r15d            # i = 0
.Lrow_loop:
    cmpq    %r9, %r15
    jge     .Lnext_col

    # Compute sum = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
    # Start with alpha * B[i][j]
    movsd   (%r14,%r15,8), %xmm1
    mulsd   %xmm0, %xmm1            # xmm1 = alpha * B[i][j]

    # k = i+1
    movq    %r15, %rbx
    incq    %rbx
.Linner_loop:
    cmpq    %r9, %rbx
    jge     .Lstore

    # Compute index: A[k*m + i]
    movq    %rbx, %rax
    imulq   %r9, %rax               # rax = k*m
    addq    %r15, %rax              # rax = k*m + i
    movsd   (%r11,%rax,8), %xmm2    # A[k][i]
    mulsd   (%r14,%rbx,8), %xmm2    # A[k][i] * B[k][j]
    mulsd   %xmm0, %xmm2            # alpha * A[k][i] * B[k][j]
    addsd   %xmm2, %xmm1

    incq    %rbx
    jmp     .Linner_loop

.Lstore:
    movsd   %xmm1, (%r14,%r15,8)

    incq    %r15
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r13
    jmp     .Lcol_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
