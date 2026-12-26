.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# A is m x m lower triangular unit (only below diagonal is stored/used)
# B is m x n, overwritten by alpha * A^T * B

trmm:
    pushq %rbp
    movq  %rsp, %rbp
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B

    # We will use:
    # r8  = m (loop counts)
    # r9  = n
    # r10 = pointer to A (row i)
    # r11 = pointer to B (column j)
    # r12 = temporary loop indices
    # r13 = column loop counter (j)
    # r14 = row loop counter (i)
    # r15 = inner k loop counter

    movq %rdi, %r8        # r8 = m
    movq %rsi, %r9        # r9 = n

    # Load alpha into all lanes of a ymm register
    vbroadcastsd %xmm0, %ymm8

    # Outer loop over rows of B (i = 0 .. m-1)
    xorl %r14d, %r14d
.Lrow_loop:
    cmpq %r8, %r14
    jge .Ldone

    # For each i, loop over columns j = 0 .. n-1
    xorl %r13d, %r13d
.Lcol_loop:
    cmpq %r9, %r13
    jge .Lnext_row

    # Compute result for B[i][j] = alpha * sum_{k=0..i} A[k][i] * B[k][j]
    # Since A is lower triangular, only k <= i are used (unit diagonal means A[i][i]=1)
    # Also A is stored column-major? No, row-major.
    # A[k][i] is at index k*m + i (since row-major, c = m)
    # B[k][j] is at index k*n + j

    # We will compute the sum in double precision in a scalar register, but to make
    # use of vectorization, we can process multiple j at a time if n is large, but
    # for simplicity we do scalar j loop. This is correct but not optimal.
    # For performance we could process multiple columns, but for correctness,
    # we'll keep it simple.

    # Initialize sum = 0
    vxorpd %xmm9, %xmm9, %xmm9   # sum (scalar)

    # k loop from 0 to i
    xorl %r15d, %r15d
.Lk_loop:
    cmpq %r14, %r15
    ja .Ldone_k          # if k > i, break

    # Load A[k][i] (but if k == i, it's 1, ignore stored value)
    cmpq %r14, %r15
    je .Ldiag_case
    # Below diagonal: A[k][i] = A[k*m + i]
    movq %r15, %rax
    imulq %r8, %rax      # rax = k * m
    addq %r14, %rax      # + i
    movq %rdx, %rbx      # rbx = A base
    leaq (%rbx,%rax,8), %rax   # address of A[k][i]
    vmovsd (%rax), %xmm10      # xmm10 = A[k][i]
    jmp .Lload_B_elem

.Ldiag_case:
    vmovsd .Lone(%rip), %xmm10 # xmm10 = 1.0

.Lload_B_elem:
    # Load B[k][j] = B[k*n + j]
    movq %r15, %rax
    imulq %r9, %rax      # rax = k * n
    addq %r13, %rax      # + j
    movq %rcx, %rbx      # rbx = B base
    leaq (%rbx,%rax,8), %rax   # address of B[k][j]
    vmovsd (%rax), %xmm11      # xmm11 = B[k][j]

    # Multiply and add to sum
    vmulsd %xmm10, %xmm11, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9

    incq %r15
    jmp .Lk_loop

.Ldone_k:
    # Multiply sum by alpha
    vmulsd %xmm8, %xmm9, %xmm9

    # Store result to B[i][j]
    movq %r14, %rax
    imulq %r9, %rax      # i * n
    addq %r13, %rax      # + j
    movq %rcx, %rbx
    leaq (%rbx,%rax,8), %rax
    vmovsd %xmm9, (%rax)

    incq %r13
    jmp .Lcol_loop

.Lnext_row:
    incq %r14
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lone: .double 1.0
