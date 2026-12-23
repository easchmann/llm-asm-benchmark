# syrk: compute C = alpha * A * A^T + beta * C on the lower triangle
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V calling convention (x86-64 Linux):
#   rdi = n
#   rsi = m
#   rdx = alpha (as bits in low 64)
#   rcx = beta  (as bits in low 64)
#   r8  = C
#   r9  = A
#
# C is n x n row-major, A is n x m row-major.
# Only lower triangle (including diagonal) of C is updated.

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    pushq   %rdi
    pushq   %rsi
    pushq   %rdx
    pushq   %rcx
    pushq   %r8
    pushq   %r9
    # Stack is now 12*8 = 96 bytes deep

    # Save n, m in callee-saved registers
    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = m

    # Load alpha and beta into XMM registers
    # alpha is in rdx (low 64 bits are the double), beta in rcx
    movq    %rdx, %xmm6    # xmm6 = alpha
    movq    %rcx, %xmm7    # xmm7 = beta

    # Pointers
    movq    %r8, %r14      # r14 = C pointer
    movq    %r9, %r15      # r15 = A pointer

    # Outer loop: for i = 0 to n-1
    xorq    %rax, %rax     # rax = i
    testq   %r12, %r12
    jle     .Ldone

.Louter_loop:
    # i = rax
    # For each j in [0, i]: compute dot product of row i and row j of A
    # Then update C[i][j] = alpha * dot + beta * C[i][j]

    # Set up inner loop over j = 0 to i
    xorq    %r11, %r11     # r11 = j

.Linner_loop:
    # j = r11
    # Compute dot product of A row i and A row j over m elements
    # A row i starts at A + i*m*8
    # A row j starts at A + j*m*8

    # Compute base pointers for row i and row j
    # row_i_ptr = r15 + rax * r13 * 8
    # row_j_ptr = r15 + r11 * r13 * 8

    movq    %rax, %rbx
    imulq   %r13, %rbx     # rbx = i * m
    shlq    $3, %rbx       # rbx = i * m * 8
    addq    %r15, %rbx     # rbx = &A[i][0]

    movq    %r11, %r10
    imulq   %r13, %r10     # r10 = j * m
    shlq    $3, %r10       # r10 = j * m * 8
    addq    %r15, %r10     # r10 = &A[j][0]

    # Compute dot product using scalar loop
    pxor    %xmm2, %xmm2   # accumulator

    movq    %r13, %rdx     # dxd = m (loop counter)
    testq   %rdx, %rdx
    jle     .Ldot_done

    # rcx = current element index
    xorq    %rcx, %rcx

.Ldot_loop:
    movsd   (%rbx,%rcx,8), %xmm4
    movsd   (%r10,%rcx,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    incq    %rcx
    cmpq    %rcx, %rdx
    jl      .Ldot_loop

.Ldot_done:
    # xmm2 = dot product
    # Compute C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] is at C + (i*n + j)*8

    movq    %rax, %rbx
    imulq   %r12, %rbx     # rbx = i * n
    addq    %r11, %rbx     # rbx = i*n + j
    shlq    $3, %rbx       # rbx = (i*n + j) * 8
    addq    %r14, %rbx     # rbx = &C[i][j]

    # Load C[i][j]
    movsd   (%rbx), %xmm4

    # alpha * dot
    mulsd   %xmm6, %xmm2   # xmm2 = alpha * dot

    # beta * C[i][j]
    mulsd   %xmm7, %xmm4   # xmm4 = beta * C[i][j]

    # result = alpha * dot + beta * C
    addsd   %xmm4, %xmm2

    # Store back
    movsd   %xmm2, (%rbx)

    # Next j
    incq    %r11
    cmpq    %r11, %rax
    jle     .Linner_loop

.Lnext_i:
    incq    %rax
    cmpq    %rax, %r12
    jl      .Louter_loop

.Ldone:
    addq    $96, %rsp
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rsi
    popq    %rdi
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk
