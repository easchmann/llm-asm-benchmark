    .text
    .globl atax
    .type atax, @function
    .p2align 4

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 calling convention:
#   %rdi = m
#   %rsi = n
#   %rdx = A   (const double *)
#   %rcx = x   (const double *)
#   %r8  = y   (double *)
#   %r9  = tmp (double *)
#
# Computes: y = A^T * (A * x)
#   Step 1: tmp = A * x,  where tmp has m elements
#           tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
#   Step 2: y = A^T * tmp, where y has n elements
#           y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]

atax:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11

    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %rbx      # rbx = x
    movq    %r8,  %r11      # r11 = y
    movq    %r9,  %r15      # r15 = tmp

    # -------------------------------------------------------
    # Step 1: tmp = A * x
    # For i = 0 to m-1:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # -------------------------------------------------------
    testq   %r12, %r12
    je      .Lstep2         # if m == 0, skip (though m >= 1)

    movq    $0, %rcx        # rcx = i (row index of A)
.Lstep1_outer:
    # Compute dot product of row i of A with x
    # Set up pointer to A[i*n]
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %r14, %rax      # rax = &A[i*n]

    xorpd   %xmm0, %xmm0    # accumulator = 0.0

    movq    $0, %rdx        # rdx = j (column index)
.Lstep1_inner:
    # Load A[i*n + j]
    movsd   (%rax,%rdx,8), %xmm1
    # Load x[j]
    movsd   (%rbx,%rdx,8), %xmm2
    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Lstep1_inner

    # Store tmp[i] = xmm0
    movsd   %xmm0, (%r15,%rcx,8)

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lstep1_outer

    # -------------------------------------------------------
    # Step 2: y = A^T * tmp
    # For j = 0 to n-1:
    #   y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
    # -------------------------------------------------------
.Lstep2:
    testq   %r13, %r13
    je      .Ldone          # if n == 0, done

    movq    $0, %rcx        # rcx = j (column index of A / element index of y)
.Lstep2_outer:
    xorpd   %xmm0, %xmm0    # accumulator = 0.0

    movq    $0, %rdx        # rdx = i (row index of A / element index of tmp)
.Lstep2_inner:
    # Load A[i*n + j]
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax      # rax = i*n + j
    addq    %r14, %rax      # rax = &A[i*n+j]
    movsd   (%rax), %xmm1
    # Load tmp[i]
    movsd   (%r15,%rdx,8), %xmm2
    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r12, %rdx
    jne     .Lstep2_inner

    # Store y[j] = xmm0
    movsd   %xmm0, (%r11,%rcx,8)

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lstep2_outer

.Ldone:
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size atax, .-atax
