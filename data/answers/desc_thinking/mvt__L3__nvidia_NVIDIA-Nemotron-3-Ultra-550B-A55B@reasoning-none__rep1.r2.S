.section .text
.global mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A

mvt:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp       # n
    movq %rsi, %r12       # x1
    movq %rdx, %r13       # x2
    movq %rcx, %r14       # y_1
    movq %r8,  %r15       # y_2
    movq %r9,  %rbx       # A

    testq %rbp, %rbp
    jle .Ldone

    # --- 1. Compute x1 += A * y_1 ---
    # Outer loop over rows i = 0 .. n-1
    xorl %eax, %eax       # i = 0
    .align 16
.Louter_x1:
    # Calculate address of row i: A + i * n * 8
    movq %rax, %rcx
    imulq %rbp, %rcx      # rcx = i * n
    leaq (%rbx,%rcx,8), %rcx  # rcx = &A[i*n]

    # Accumulator for x1[i] (dot product of row i and y_1)
    vxorpd %xmm0, %xmm0, %xmm0  # xmm0 = 0.0

    # Inner loop: j = 0 .. n-1, step 4
    xorl %edx, %edx       # j = 0
    .align 16
.Linner_x1_vec:
    # Load A[i][j..j+3] (4 doubles from row i)
    vmovupd (%rcx,%rdx,8), %ymm1

    # Load y_1[j..j+3]
    vmovupd (%r14,%rdx,8), %ymm2

    # Multiply and accumulate: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq $4, %rdx
    cmpq %rbp, %rdx
    jl .Linner_x1_vec

    # Horizontal reduction of ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1   # High 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add low 128
    # Result in xmm0[0]

    # Scalar remainder loop for x1
    cmpq %rbp, %rdx
    je .Lx1_store
    subq $4, %rdx
.Linner_x1_scalar:
    vmovsd (%rcx,%rdx,8), %xmm1     # A[i][j]
    vmovsd (%r14,%rdx,8), %xmm2     # y_1[j]
    vfmadd231sd %xmm2, %xmm1, %xmm0 # xmm0 += A[i][j] * y_1[j]
    incq %rdx
    cmpq %rbp, %rdx
    jl .Linner_x1_scalar

.Lx1_store:
    # Update x1[i] += accumulator
    vaddsd (%r12,%rax,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rax,8)

    incq %rax
    cmpq %rbp, %rax
    jl .Louter_x1

    # --- 2. Compute x2 += A^T * y_2 ---
    # Initialize x2[0..n-1] = 0.0
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    .align 16
.Linit_x2_vec:
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rbp, %rax
    jl .Linit_x2_vec
    cmpq %rbp, %rax
    je .Linit_x2_done
    subq $4, %rax
.Linit_x2_scalar:
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Linit_x2_scalar

.Linit_x2_done:
    # Outer loop over rows i = 0 .. n-1
    xorl %eax, %eax       # i = 0
    .align 16
.Louter_x2:
    # Calculate address of row i: A + i * n * 8
    movq %rax, %rcx
    imulq %rbp, %rcx      # rcx = i * n
    leaq (%rbx,%rcx,8), %rcx  # rcx = &A[i*n]

    # Broadcast y_2[i] to YMM
    vmovsd (%r15,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1    # ymm1 = [y_2[i], y_2[i], y_2[i], y_2[i]]

    # Inner loop: j = 0 .. n-1, step 4
    xorl %edx, %edx       # j = 0
    .align 16
.Linner_x2_vec:
    # Load A[i][j..j+3] (row i, columns j..j+3)
    vmovupd (%rcx,%rdx,8), %ymm0

    # Load current x2[j..j+3]
    vmovupd (%r13,%rdx,8), %ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vfmadd231pd %ymm1, %ymm0, %ymm2

    # Store updated x2[j..j+3]
    vmovupd %ymm2, (%r13,%rdx,8)

    addq $4, %rdx
    cmpq %rbp, %rdx
    jl .Linner_x2_vec

    # Scalar remainder loop for x2
    cmpq %rbp, %rdx
    je .Lnext_row_x2
    subq $4, %rdx
.Linner_x2_scalar:
    vmovsd (%rcx,%rdx,8), %xmm0     # A[i][j]
    vmulsd %xmm1, %xmm0, %xmm0      # A[i][j] * y_2[i]
    vaddsd (%r13,%rdx,8), %xmm0, %xmm0 # x2[j] += ...
    vmovsd %xmm0, (%r13,%rdx,8)
    incq %rdx
    cmpq %rbp, %rdx
    jl .Linner_x2_scalar

.Lnext_row_x2:
    incq %rax
    cmpq %rbp, %rax
    jl .Louter_x2

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
