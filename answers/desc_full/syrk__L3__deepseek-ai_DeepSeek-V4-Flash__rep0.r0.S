.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
# rdx = C, rcx = A
syrk:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r8        # r8 = n
    movq  %rsi, %r9        # r9 = m

    # Precompute 8*m (for row strides in A)
    leaq  (%r9,%r9,8), %r10   # r10 = m*8 (each double is 8 bytes)
    leaq  (%r9,%r9,8), %r11   # r11 = m*8 (temp for stride of A rows)

    # Precompute 8*n for C row stride
    leaq  (%r8,%r8,8), %r12   # r12 = n*8

    # Copy beta scalar to all lanes for vector ops (we'll use scalar for beta)
    movsd %xmm1, %xmm1
    # keep alpha in xmm0

    # Loop over rows i = 0 .. n-1
    xorq  %r13, %r13           # i = 0
.Louter_loop:
    cmpq  %r8, %r13
    jge   .Ldone

    # Pointer to C[i][0] = C + i*n
    movq  %r12, %rax
    imulq %r13, %rax
    leaq  (%rdx,%rax), %r14    # r14 = &C[i][0]

    # Pointer to A[i][0] = A + i*m
    movq  %r10, %rax
    imulq %r13, %rax
    leaq  (%rcx,%rax), %r15    # r15 = &A[i][0]

    # For each j in 0 .. i (lower triangle)
    xorq  %rbx, %rbx           # j = 0
.Linner_loop:
    cmpq  %r13, %rbx
    jg    .Lnext_i             # j > i, move to next i

    # Pointer to A[j][0] = A + j*m
    movq  %r10, %rax
    imulq %rbx, %rax
    leaq  (%rcx,%rax), %r12    # r12 = &A[j][0] (reuse r12)

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    xorpd %xmm2, %xmm2         # sum = 0.0
    xorq  %r11, %r11           # k = 0 (use r11 as k counter)
.Ldot_loop:
    cmpq  %r9, %r11
    jge   .Ldot_done

    movsd (%r15,%r11,8), %xmm3
    movsd (%r12,%r11,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq  %r11
    jmp   .Ldot_loop
.Ldot_done:

    # tmp = alpha * sum + beta * C[i][j]
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3         # alpha * sum
    movsd (%r14,%rbx,8), %xmm4 # C[i][j]
    mulsd %xmm1, %xmm4         # beta * C[i][j]
    addsd %xmm3, %xmm4

    # store back to C[i][j]
    movsd %xmm4, (%r14,%rbx,8)

    incq  %rbx
    jmp   .Linner_loop

.Lnext_i:
    incq  %r13
    jmp   .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size syrk, .-syrk
