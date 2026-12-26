.globl trmv
.type trmv, @function
.align 16

trmv:
    # System V AMD64 ABI arguments:
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Early exit if n <= 0
    testq   %rdi, %rdi
    jle     .L_done

    # Setup loop invariants in callee-saved registers
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = L
    movq    %rdx, %r14        # r14 = x
    movq    %rcx, %r15        # r15 = y

    xorq    %rax, %rax        # rax = row index i = 0

.L_outer_loop:
    # Calculate row pointer: L + i * n * 8
    movq    %rax, %rbx
    imulq   %r12, %rbx        # rbx = i * n
    leaq    (%r13,%rbx,8), %rbx  # rbx = &L[i*n] (row start)

    # Row length = i + 1
    leaq    1(%rax), %r9      # r9 = row length (i+1)

    # Initialize sum to 0
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r8, %r8          # r8 = column index j = 0

    # Vectorized loop: process 4 elements per iteration (AVX2)
    cmpq    $4, %r9
    jl      .L_scalar_loop

    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = partial sums (4 lanes)

.L_vec_loop:
    # Load 4 doubles from L and x
    vmovupd (%rbx,%r8,8), %ymm2
    vmovupd (%r14,%r8,8), %ymm3
    # Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r8
    cmpq    %r9, %r8
    jl      .L_vec_loop

    # Horizontal reduction of ymm1 (4 doubles) -> xmm0 (scalar)
    # Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    # Horizontal add within xmm1 (2 doubles -> 1 double)
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0        # Move scalar sum to xmm0

.L_scalar_loop:
    # Scalar cleanup for remaining elements (j < row_length)
    cmpq    %r9, %r8
    jge     .L_store_result

.L_scalar_body:
    vmovsd  (%rbx,%r8,8), %xmm1     # Load L[i,j]
    vmulsd  (%r14,%r8,8), %xmm1, %xmm1 # Multiply by x[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # Accumulate
    incq    %r8
    cmpq    %r9, %r8
    jl      .L_scalar_body

.L_store_result:
    # Store y[i] = sum
    vmovsd  %xmm0, (%r15,%rax,8)

    # Next row
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret

.size trmv, .-trmv

