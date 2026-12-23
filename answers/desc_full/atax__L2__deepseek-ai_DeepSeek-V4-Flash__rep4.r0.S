.text
.globl atax

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

atax:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12          # r12 = m
    movq  %rsi, %r13          # r13 = n

    # ---- Step 1: tmp = A * x (matrix-vector multiply, result length m)
    # For each row i = 0..m-1:
    #   sum = 0
    #   for j = 0..n-1: sum += A[i*n + j] * x[j]
    #   tmp[i] = sum

    xorq  %r14, %r14          # r14 = i (row index)
.Lrow_loop:
    cmpq  %r12, %r14          # i >= m?
    jge   .Lrow_done

    # compute row index * n -> row_offset
    movq  %r14, %rax
    imulq %r13, %rax          # rax = i*n
    leaq  (%rdx,%rax,8), %r15 # r15 = &A[i*n]

    # initialize sum = 0
    xorpd %xmm0, %xmm0

    xorq  %r10, %r10          # r10 = j (column index)
.Lcol_loop:
    cmpq  %r13, %r10          # j >= n?
    jge   .Lcol_done

    movsd (%r15,%r10,8), %xmm1    # A[i*n + j]
    movsd (%rcx,%r10,8), %xmm2    # x[j]
    mulsd %xmm2, %xmm1            # product
    addsd %xmm1, %xmm0            # sum += product

    incq  %r10
    jmp  .Lcol_loop

.Lcol_done:
    movsd %xmm0, (%r9,%r14,8)     # tmp[i] = sum

    incq  %r14
    jmp  .Lrow_loop

.Lrow_done:

    # ---- Step 2: y = A^T * tmp (matrix-transpose times vector, result length n)
    # For each j = 0..n-1:
    #   sum = 0
    #   for i = 0..m-1: sum += A[i*n + j] * tmp[i]
    #   y[j] = sum

    xorq  %r14, %r14          # r14 = j (column index)
.Lcol_out_loop:
    cmpq  %r13, %r14          # j >= n?
    jge   .Lout_done

    xorpd %xmm0, %xmm0

    xorq  %r10, %r10          # r10 = i (row index)
.Lrow_in_loop:
    cmpq  %r12, %r10          # i >= m?
    jge   .Lrow_in_done

    # A[i*n + j] = A[i*n + j]
    movq  %r10, %rax
    imulq %r13, %rax          # rax = i*n
    addq  %r14, %rax          # rax = i*n + j
    movsd (%rdx,%rax,8), %xmm1    # A[i*n + j]
    movsd (%r9,%r10,8), %xmm2     # tmp[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq  %r10
    jmp  .Lrow_in_loop

.Lrow_in_done:
    movsd %xmm0, (%r8,%r14,8)     # y[j] = sum

    incq  %r14
    jmp  .Lcol_out_loop

.Lout_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
