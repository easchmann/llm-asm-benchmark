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

    # Initialize x2[0..n-1] = 0.0 (accumulator for A^T * y_2)
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    .align 16
.Linit_x2_vec:
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rbp, %rax
    jl .Linit_x2_vec
    # Handle remainder if n not multiple of 4
    cmpq %rbp, %rax
    je .Linit_done
    subq $4, %rax
.Linit_x2_scalar:
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Linit_x2_scalar

.Linit_done:
    # Main loop over rows i = 0 .. n-1
    xorl %eax, %eax       # i = 0
    .align 16
.Louter_loop:
    # Calculate address of row i: A + i * n * 8
    movq %rax, %rcx
    imulq %rbp, %rcx      # rcx = i * n
    leaq (%rbx,%rcx,8), %rcx  # rcx = &A[i*n]

    # Load y_1[i] (scalar for x1 update)
    vmovsd (%r14,%rax,8), %xmm10   # y_1[i]

    # Broadcast y_2[i] to YMM for x2 vector update
    vmovsd (%r15,%rax,8), %xmm11   # y_2[i]
    vbroadcastsd %xmm11, %ymm11    # ymm11 = [y_2[i], y_2[i], y_2[i], y_2[i]]

    # Accumulator for x1[i] (dot product of row i and y_1)
    vxorpd %xmm12, %xmm12, %xmm12  # xmm12 = 0.0 (use xmm for scalar acc)

    # Inner loop: j = 0 .. n-1, step 4
    xorl %edx, %edx       # j = 0
    .align 16
.Linner_loop:
    # Load A[i][j..j+3] (4 doubles from row i)
    vmovupd (%rcx,%rdx,8), %ymm0

    # Load y_1[j..j+3]
    vmovupd (%r14,%rdx,8), %ymm1

    # Load current x2[j..j+3] (accumulator for column j)
    vmovupd (%r13,%rdx,8), %ymm2

    # --- Compute x1[i] += A[i][j..j+3] * y_1[j..j+3] ---
    # Multiply and accumulate into ymm12 (widened to ymm for throughput)
    vfmadd231pd %ymm1, %ymm0, %ymm12

    # --- Compute x2[j..j+3] += A[i][j..j+3] * y_2[i] ---
    # ymm11 holds broadcasted y_2[i]
    vfmadd231pd %ymm11, %ymm0, %ymm2

    # Store updated x2[j..j+3]
    vmovupd %ymm2, (%r13,%rdx,8)

    addq $4, %rdx
    cmpq %rbp, %rdx
    jl .Linner_loop

    # --- Horizontal reduction of x1 accumulator (ymm12 -> scalar) ---
    # ymm12 has 4 partial sums. Sum them.
    vextractf128 $1, %ymm12, %xmm13   # High 128 bits
    vaddpd %xmm13, %xmm12, %xmm12     # Add high to low
    vhaddpd %xmm12, %xmm12, %xmm12    # Horizontal add low 128
    # Result in xmm12[0]

    # --- Update x1[i] ---
    vaddsd (%r12,%rax,8), %xmm12, %xmm12
    vmovsd %xmm12, (%r12,%rax,8)

    incq %rax
    cmpq %rbp, %rax
    jl .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
