.globl jacobi1d

.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Check if n <= 2 (no interior points)
    cmpq $2, %rsi
    jle .Lreturn

    # Save original arguments
    movq %rdi, %r15          # tsteps
    movq %rsi, %r14          # n

    # Compute inner_count = n - 2
    subq $2, %r14

    # Compute number of full vector iterations (4 doubles each)
    movq %r14, %r13
    shrq $2, %r13            # vec_count = inner_count / 4

    # Compute remainder (0-3)
    movq %r14, %r12
    andq $3, %r12            # rem = inner_count % 4

    # Precompute 1/3.0 in xmm0
    movsd .Lthirds(%rip), %xmm0
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1       # xmm1 = 1.0 / 3.0

    # Broadcast to ymm2 for vector operations
    vbroadcastsd %xmm1, %ymm2

    # Setup source/destination pointers for pass 1
    # rdx = A, rcx = B (kept as is)

    # Outer loop over tsteps
    xorl %ebx, %ebx
.Louter_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # Pass 1: Compute B[1..n-2] from A[0..n-1]
    # Vectorized portion
    testq %r13, %r13
    jz .Lpass1_scalar

    movq %rdx, %rdi          # A_base
    movq %rcx, %rsi          # B_base
    movq %r13, %r8           # vector loop counter
    xorl %r9d, %r9d          # offset counter

.Lpass1_vec_loop:
    # Load three consecutive A vectors (unaligned)
    vmovupd (%rdi,%r9,8), %ymm3    # A[i-1..i+2]
    vmovupd 8(%rdi,%r9,8), %ymm4   # A[i..i+3]
    vmovupd 16(%rdi,%r9,8), %ymm5  # A[i+1..i+4]

    # Add them
    vaddpd %ymm4, %ymm3, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6

    # Multiply by 1/3
    vmulpd %ymm2, %ymm6, %ymm6

    # Store to B
    vmovupd %ymm6, (%rsi,%r9,8)

    # Advance offset by 4 doubles (32 bytes)
    addq $4, %r9
    decq %r8
    jnz .Lpass1_vec_loop

.Lpass1_scalar:
    # Scalar tail for pass 1
    testq %r12, %r12
    jz .Lpass2

    # Calculate starting index for tail: 1 + vec_count*4
    movq %r13, %r8
    shlq $2, %r8
    incq %r8                 # i = vec_count*4 + 1

    # Tail loop counter
    movq %r12, %r9

.Lpass1_scalar_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq %r8, %r10
    decq %r10                # i-1
    movsd (%rdx,%r10,8), %xmm3
    movsd (%rdx,%r8,8), %xmm4
    addq $1, %r10
    movsd (%rdx,%r10,8), %xmm5
    addpd %xmm4, %xmm3
    addpd %xmm5, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%r8,8)

    incq %r8
    decq %r9
    jnz .Lpass1_scalar_loop

.Lpass2:
    # Pass 2: Compute A[1..n-2] from B[0..n-1]
    # Vectorized portion
    testq %r13, %r13
    jz .Lpass2_scalar

    movq %rcx, %rdi          # B_base (source)
    movq %rdx, %rsi          # A_base (dest)
    movq %r13, %r8           # vector loop counter
    xorl %r9d, %r9d

.Lpass2_vec_loop:
    vmovupd (%rdi,%r9,8), %ymm3    # B[i-1..i+2]
    vmovupd 8(%rdi,%r9,8), %ymm4   # B[i..i+3]
    vmovupd 16(%rdi,%r9,8), %ymm5  # B[i+1..i+4]

    vaddpd %ymm4, %ymm3, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm2, %ymm6, %ymm6

    vmovupd %ymm6, (%rsi,%r9,8)

    addq $4, %r9
    decq %r8
    jnz .Lpass2_vec_loop

.Lpass2_scalar:
    testq %r12, %r12
    jz .Louter_continue

    movq %r13, %r8
    shlq $2, %r8
    incq %r8

    movq %r12, %r9

.Lpass2_scalar_loop:
    movq %r8, %r10
    decq %r10
    movsd (%rcx,%r10,8), %xmm3
    movsd (%rcx,%r8,8), %xmm4
    addq $1, %r10
    movsd (%rcx,%r10,8), %xmm5
    addpd %xmm4, %xmm3
    addpd %xmm5, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx,%r8,8)

    incq %r8
    decq %r9
    jnz .Lpass2_scalar_loop

.Louter_continue:
    incq %rbx
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lreturn:
    # Restore registers and return for n <= 2
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.Lthirds:
    .double 3.0
.Lone:
    .double 1.0
