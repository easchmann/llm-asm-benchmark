.globl mvt
.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r14       # r14 = n
    movq %rsi, %r12       # r12 = x1
    movq %rdx, %r13       # r13 = x2
    movq %rcx, %r10       # r10 = y_1
    movq %r8, %r11        # r11 = y_2
    movq %r9, %rbx        # rbx = A

    # Check if n is zero (though spec says n >= 1)
    testq %r14, %r14
    jz .done

    # Part 1: x1[i] += sum_j A[i][j] * y_1[j]
    xorq %r15, %r15       # i = 0
.Lrow_loop:
    xorpd %xmm0, %xmm0    # sum = 0.0
    xorq %rcx, %rcx       # j = 0
    movq %r15, %rax
    imulq %r14, %rax      # rax = i*n
    leaq (%rbx,%rax,8), %r9  # pointer to row i of A

.Lcol_loop:
    movsd (%r9,%rcx,8), %xmm1     # A[i][j]
    mulsd (%r10,%rcx,8), %xmm1    # * y_1[j]
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r14, %rcx
    jl .Lcol_loop

    movsd %xmm0, %xmm1
    addsd (%r12,%r15,8), %xmm1
    movsd %xmm1, (%r12,%r15,8)    # x1[i] += sum

    incq %r15
    cmpq %r14, %r15
    jl .Lrow_loop

    # Part 2: x2[i] += sum_j A[j][i] * y_2[j]
    xorq %r15, %r15       # i = 0
.Lcol_outer:
    xorpd %xmm0, %xmm0    # sum = 0.0
    xorq %rcx, %rcx       # j = 0

.Lrow_inner:
    movq %rcx, %rax
    imulq %r14, %rax      # rax = j*n
    leaq (%rbx,%rax,8), %r9  # pointer to row j of A
    movsd (%r9,%r15,8), %xmm1     # A[j][i]
    mulsd (%r11,%rcx,8), %xmm1    # * y_2[j]
    addsd %xmm1, %xmm0
    incq %rcx
    cmpq %r14, %rcx
    jl .Lrow_inner

    movsd %xmm0, %xmm1
    addsd (%r13,%r15,8), %xmm1
    movsd %xmm1, (%r13,%r15,8)    # x2[i] += sum

    incq %r15
    cmpq %r14, %r15
    jl .Lcol_outer

.done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
