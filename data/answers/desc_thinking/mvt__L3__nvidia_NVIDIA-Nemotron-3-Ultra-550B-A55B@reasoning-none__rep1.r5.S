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
    # Initialize accumulator for x2[j]
    vxorpd %xmm2, %xmm2, %xmm2  # xmm2 = 0.0

    # Inner loop: i = 0 .. n-1, step 4
    xorl %edx, %edx       # i = 0
    .align 16
.Linner_x2_vec:
    # Load y_2[i..i+3]
    vmovupd (%r15,%rdx,8), %ymm0

    # Load 4 elements from column j at rows i..i+3
    # A[i][j] = A[i*n + j]
    vmovsd (%rbx,%rdx,8), %xmm1        # A[i*n + j]
    vmovsd 8(%rbx,%rdx,8), %xmm3       # A[(i+1)*n + j] - WRONG! stride is n, not 1.
    # The previous code had a fundamental bug here: it assumed column elements are contiguous.
    # They are separated by n elements (row stride).
    # We must load with stride n*8.
    
    # Correct loading for column j with stride n:
    # We need to compute base address for each row: A + (i+k)*n*8 + j*8
    # Since we cannot easily vectorize strided loads without AVX2 gather (slow),
    # we fall back to scalar loads for the column elements, but keep y_2 vector load.
    
    # Load A[i][j], A[i+1][j], A[i+2][j], A[i+3][j] into xmm registers
    movq %rdx, %r8
    imulq %rbp, %r8
    leaq (%rbx,%r8,8), %r8          # r8 = &A[i*n + j]
    
    vmovsd (%r8), %xmm1             # A[i][j]
    leaq (%r8,%rbp,8), %r9          # r9 = &A[(i+1)*n + j]
    vmovsd (%r9), %xmm3             # A[i+1][j]
    leaq (%r9,%rbp,8), %r10         # r10 = &A[(i+2)*n + j]
    vmovsd (%r10), %xmm4            # A[i+2][j]
    leaq (%r10,%rbp,8), %r11        # r11 = &A[(i+3)*n + j]
    vmovsd (%r11), %xmm5            # A[i+3][j]

    # Pack into ymm register: [A[i][j], A[i+1][j], A[i+2][j], A[i+3][j]]
    vinsertf128 $1, %xmm3, %ymm1, %ymm1  # ymm1 low = xmm1, high = xmm3
    vinsertf128 $1, %xmm5, %ymm3, %ymm3  # ymm3 low = xmm4, high = xmm5 (reuse ymm3)
    # Now combine? Actually vinsertf128 only works on 128-bit lanes.
    # Better: use vinsertf128 to build ymm1 = {xmm1, xmm3} and ymm3 = {xmm4, xmm5}
    # Then we need to add them? No, we want one vector of 4 elements.
    # AVX doesn't have cross-lane shuffle for this easily.
    # Alternative: use 128-bit operations twice.
    
    # Let's process 2 elements at a time using xmm registers to avoid cross-lane issues.
    # This simplifies logic and is still faster than full scalar.

    # Process first 2 elements (i, i+1)
    vmovupd (%r15,%rdx,8), %xmm0        # y_2[i], y_2[i+1]
    vmovsd (%r8), %xmm3                 # A[i][j]
    leaq (%r8,%rbp,8), %r9
    vmovsd (%r9), %xmm4                 # A[i+1][j]
    vunpcklpd %xmm4, %xmm3, %xmm3       # xmm3 = [A[i][j], A[i+1][j]]
    vmulpd %xmm0, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3         # xmm3[0] = sum
    vaddsd %xmm3, %xmm2, %xmm2

    # Process next 2 elements (i+2, i+3)
    leaq (%r9,%rbp,8), %r10
    vmovupd 16(%r15,%rdx,8), %xmm0      # y_2[i+2], y_2[i+3]
    vmovsd (%r10), %xmm3                # A[i+2][j]
    leaq (%r10,%rbp,8), %r11
    vmovsd (%r11), %xmm4                # A[i+3][j]
    vunpcklpd %xmm4, %xmm3, %xmm3       # xmm3 = [A[i+2][j], A[i+3][j]]
    vmulpd %xmm0, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    addq $4, %rdx
    cmpq %rbp, %rdx
    jl .Linner_x2_vec

    # Scalar remainder loop for i
    cmpq %rbp, %rdx
    jge .Lx2_store
.Linner_x2_scalar:
    movq %rdx, %r8
    imulq %rbp, %r8
    leaq (%rbx,%r8,8), %r8              # r8 = &A[i*n + j]
    vmovsd (%r8), %xmm3                 # A[i][j]
    vmovsd (%r15,%rdx,8), %xmm4         # y_2[i]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rdx
    cmpq %rbp, %rdx
    jl .Linner_x2_scalar

.Lx2_store:
    # Update x2[j] += accumulator
    vaddsd (%r13,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)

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
