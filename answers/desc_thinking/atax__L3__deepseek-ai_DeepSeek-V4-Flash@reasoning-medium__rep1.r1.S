.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
atax:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx      # m
    movq %rsi, %rbp      # n
    movq %rdx, %r12      # A
    movq %rcx, %r13      # x
    movq %r8, %r14       # y
    movq %r9, %r15       # tmp

    # ---- Compute tmp = A * x ----
    xorq %r8, %r8        # i = 0
.L1_outer:
    cmpq %rbx, %r8
    jge .L1_done

    # rdx = &A[i][0]
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r12,%rax,8), %rdx

    xorpd %xmm0, %xmm0   # sum = 0.0
    xorq %rcx, %rcx      # j = 0
.L1_inner:
    cmpq %rbp, %rcx
    jge .L1_inner_end
    movsd (%rdx,%rcx,8), %xmm1
    movsd (%r13,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .L1_inner
.L1_inner_end:
    movsd %xmm0, (%r15,%r8,8)   # tmp[i] = sum
    incq %r8
    jmp .L1_outer
.L1_done:

    # ---- Zero y ----
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx
.Lzero:
    cmpq %rbp, %rcx
    jge .Lzero_done
    movsd %xmm0, (%r14,%rcx,8)
    incq %rcx
    jmp .Lzero
.Lzero_done:

    # ---- Compute y = A^T * tmp ----
    xorq %r8, %r8        # i = 0
.L2_outer:
    cmpq %rbx, %r8
    jge .L2_done

    # rdx = &A[i][0]
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r12,%rax,8), %rdx

    movsd (%r15,%r8,8), %xmm1   # t = tmp[i]
    xorq %rcx, %rcx      # j = 0
.L2_inner:
    cmpq %rbp, %rcx
    jge .L2_inner_end
    movsd (%rdx,%rcx,8), %xmm2   # A[i][j]
    mulsd %xmm1, %xmm2
    movsd (%r14,%rcx,8), %xmm3   # y[j]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r14,%rcx,8)   # y[j] += A[i][j] * t
    incq %rcx
    jmp .L2_inner
.L2_inner_end:
    incq %r8
    jmp .L2_outer
.L2_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
