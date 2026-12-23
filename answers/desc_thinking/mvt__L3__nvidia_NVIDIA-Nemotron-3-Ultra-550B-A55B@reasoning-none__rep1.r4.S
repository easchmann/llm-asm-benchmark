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
    jl .Linner_x1_scalar
    jmp .Lx1_store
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
    # Optimized: loop over columns j (outer) and rows i (inner) for contiguous memory access
    xorl %eax, %eax       # j = 0
    .align 16
.Louter_x2:
    # Inner loop: i = 0 .. n-1, step 4
    xorl %edx, %edx       # i = 0
    .align 16
.Linner_x2_vec:
    # Load y_2[i..i+3]
    vmovupd (%r15,%rdx,8), %ymm0

    # Load x2[j..j+3] (broadcast each element to YMM)
    vmovsd (%r13,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # x2[j] += sum_i A[i][j] * y_2[i]
    # We accumulate in xmm2 (scalar) but process 4 i's at a time
    vxorpd %xmm2, %xmm2, %xmm2

    movq %rax, %rcx       # column j
    movq %rdx, %r8        # row start i
    movq %rbp, %r9        # n
    movq %rbx, %r10       # A
    movq %r15, %r11       # y_2

    # Loop over i step 4
    .align 16
.Lcol_loop_vec:
    # Load 4 elements from column j at rows i..i+3
    # A[i][j] = A[i*n + j]
    vmovsd (%r10,%r8,8), %xmm3        # A[i][j]
    vmovsd 8(%r10,%r8,8), %xmm4       # A[i+1][j]
    vmovsd 16(%r10,%r8,8), %xmm5      # A[i+2][j]
    vmovsd 24(%r10,%r8,8), %xmm6      # A[i+3][j]
    vinsertf128 $1, %xmm4, %ymm3, %ymm3  # ymm3 = [A[i][j], A[i+1][j], A[i+2][j], A[i+3][j]] (low)
    vinsertf128 $1, %xmm6, %ymm5, %ymm5  # ymm5 = [A[i+4][j]...] - not needed, we only do 4

    # Actually, better to load y_2 vector and multiply
    # Load y_2[i..i+3] into ymm4
    vmovupd (%r11,%r8,8), %ymm4

    # Multiply A_col * y_2_vec
    vmulpd %ymm4, %ymm3, %ymm3

    # Horizontal add of ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    addq $4, %r8
    cmpq %r9, %r8
    jl .Lcol_loop_vec

    # Scalar remainder for i
    cmpq %r9, %r8
    jge .Lcol_store
.Lcol_loop_scalar:
    vmovsd (%r10,%r8,8), %xmm3        # A[i][j]
    vmovsd (%r11,%r8,8), %xmm4        # y_2[i]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %r8
    cmpq %r9, %r8
    jl .Lcol_loop_scalar

.Lcol_store:
    # Update x2[j] += accumulator
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)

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
