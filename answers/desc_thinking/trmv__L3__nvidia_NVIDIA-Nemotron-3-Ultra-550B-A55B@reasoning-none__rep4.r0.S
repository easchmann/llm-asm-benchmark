.globl trmv
.type trmv, @function
.align 16

trmv:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Argument registers (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Check if n <= 0 (though problem says n >= 1, good practice)
    testq   %rdi, %rdi
    jle     .L_done

    # Setup loop invariants
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = L
    movq    %rdx, %r14        # r14 = x
    movq    %rcx, %r15        # r15 = y

    xorq    %rax, %rax        # rax = row index i = 0

.L_outer_loop:
    # Compute y[i] = sum_{j=0..i} L[i*n + j] * x[j]
    # Address of L[i] row start: L + i * n * 8
    # Address of x[0]: x
    # We accumulate in xmm0 (scalar double)

    # Calculate row pointer: r13 + rax * r12 * 8
    leaq    (%r13,%rax,8), %rbx     # rbx = L + i*8 (temp)
    imulq   %r12, %rbx              # rbx = (L/8 + i) * n? No.
    # Correct calculation: offset = i * n * 8
    # rax = i, r12 = n
    movq    %rax, %rbx
    imulq   %r12, %rbx              # rbx = i * n
    salq    $3, %rbx                # rbx = i * n * 8 (byte offset)
    addq    %r13, %rbx              # rbx = &L[i*n] (row start)

    # Vectorized dot product for j = 0 to i
    xorpd   %xmm0, %xmm0            # sum = 0.0
    xorq    %r8, %r8                # r8 = j = 0

    # Check if we can use vectorized loop (at least 4 elements remaining in row)
    # Row length = i + 1 (indices 0..i)
    leaq    1(%rax), %r9            # r9 = i + 1 (row length)
    cmpq    $4, %r9
    jl      .L_scalar_loop          # If row length < 4, go scalar

    # Vector loop: process 4 doubles per iteration (AVX2 ymm registers)
    # Use ymm1 for L data, ymm2 for x data, ymm3 for partial sums
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = 4 partial sums

.L_vec_loop:
    # Load 4 doubles from L row (rbx + j*8)
    vmovupd (%rbx,%r8,8), %ymm1
    # Load 4 doubles from x (r14 + j*8)
    vmovupd (%r14,%r8,8), %ymm2
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    addq    $4, %r8
    # Check if j+4 <= i
    leaq    4(%r8), %r10
    cmpq    %r9, %r10
    jle     .L_vec_loop

    # Horizontal add of ymm3 (4 partial sums -> 1 sum)
    # Extract high 128 bits
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3     # xmm3 = low + high (2 sums)
    vhaddpd %xmm3, %xmm3, %xmm3     # xmm3[0] = sum of 4 elements
    vmovsd  %xmm3, %xmm0            # Move scalar sum to xmm0

.L_scalar_loop:
    # Scalar cleanup for remaining j (j < i+1)
    cmpq    %r9, %r8
    jge     .L_store_result

.L_scalar_loop_body:
    vmovsd  (%rbx,%r8,8), %xmm1     # Load L[i,j]
    vmulsd  (%r14,%r8,8), %xmm1, %xmm1 # Multiply by x[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # Accumulate
    incq    %r8
    cmpq    %r9, %r8
    jl      .L_scalar_loop_body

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
    popq    %rbx

    # Epilogue
    popq    %rbp
    ret

.size trmv, .-trmv
