    .text
    .globl cholesky
cholesky:
    # rdi = n, rsi = A
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # A

    xorl    %r12d, %r12d        # j = 0
    testq   %r15, %r15
    jz      .Ldone_zero

.Louter_loop:
    # compute d = A[j*n + j]
    movq    %r12, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    movsd   (%r14,%rax,8), %xmm0    # d

    movq    %r12, %r13              # k = 0
    testq   %r13, %r13
    jle     .Lno_diag_sub

.Ldiag_sub:
    # d -= A[j*n+k] * A[j*n+k]
    movq    %r12, %rax
    imulq   %r15, %rax
    addq    %r13, %rax
    movsd   (%r14,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0

    incq    %r13
    cmpq    %r12, %r13
    jl      .Ldiag_sub

.Lno_diag_sub:
    # check if d > 0.0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail

    # d = sqrt(d)
    sqrtsd  %xmm0, %xmm0
    movq    %r12, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    movsd   %xmm0, (%r14,%rax,8)       # A[j*n+j] = d

    # for i = j+1 .. n-1
    leaq    1(%r12), %r13             # i = j+1
    cmpq    %r15, %r13
    jge     .Lnext_j

.Lrow_loop:
    # compute s = A[i*n+j]
    movq    %r13, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    movsd   (%r14,%rax,8), %xmm2       # s

    # k loop for column update
    xorl    %ebx, %ebx                # k=0
    testq   %r12, %r12
    jle     .Lno_col_sub

.Lcol_sub:
    # s -= A[i*n+k] * A[j*n+k]
    movq    %r13, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm3      # A[i*n+k]
    movq    %r12, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm4      # A[j*n+k]
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lcol_sub

.Lno_col_sub:
    # A[i*n+j] = s / d
    movq    %r13, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%r14,%rax,8)

    incq    %r13
    cmpq    %r15, %r13
    jl      .Lrow_loop

.Lnext_j:
    incq    %r12
    cmpq    %r15, %r12
    jl      .Louter_loop

    xorl    %eax, %eax
    jmp     .Ldone

.Lfail:
    movq    %r12, %rax
    incq    %rax
    jmp     .Ldone

.Ldone_zero:
    xorl    %eax, %eax

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
