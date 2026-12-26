.globl jacobi1d
.text

# Constant: 1/3.0 as a double
.align 8
recip3:
    .double 0.33333333333333333333

# Constant: vector of four 1/3.0 values
.align 32
vec_recip3:
    .double 0.33333333333333333333, 0.33333333333333333333, 0.33333333333333333333, 0.33333333333333333333

# Function: void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes

    # Move arguments to callee-saved registers
    movq %rdi, %rbx        # rbx = tsteps
    movq %rsi, %rbp        # rbp = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = B

    # Load reciprocal of 3 into xmm1 (scalar) and ymm0 (vector)
    vmovupd vec_recip3(%rip), %ymm0   # ymm0 = [1/3, 1/3, 1/3, 1/3]
    vmovsd recip3(%rip), %xmm1        # xmm1 = 1/3 (scalar)

    # Compute number of interior points: n-2
    leaq -2(%rbp), %r14     # r14 = n-2

    # Compute vector count and remainder for AVX (4 doubles per vector)
    movq %r14, %r15         # r15 = n-2
    shrq $2, %r15           # r15 = (n-2) / 4  (number of full vectors)
    andq $3, %r14           # r14 = (n-2) % 4  (remainder)

    # Outer loop over tsteps
.Louter_loop:
    testq %rbx, %rbx
    jle .Ldone

    # === Inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ===
    # Vectorized part: process 4 elements at a time
    movq %r15, %rcx         # rcx = vector count
    testq %rcx, %rcx
    jz .Lscalar1_start      # If no vectors, go scalar

    xorq %r8, %r8           # r8 = current i index (0-based), start at 0
    movq $4, %r9            # step = 4 doubles per vector

.Lvector_loop1:
    # For the i-th set of 4 elements (i = 1, 5, 9, ...):
    # Load A[i-1], A[i], A[i+1], A[i+2], A[i+3]
    # i-1 = r8+0, i = r8+1, i+1 = r8+2 etc.
    # Addresses: A + (r8)*8 covers A[i-1] through A[i+2]
    leaq (%r12,%r8,8), %rax     # rax = A + r8*8
    vmovupd (%rax), %ymm2       # ymm2 = A[i-1..i+2]
    vmovupd 8(%rax), %ymm3      # ymm3 = A[i..i+3]
    vmovupd 16(%rax), %ymm4     # ymm4 = A[i+1..i+4]
    vaddpd %ymm3, %ymm2, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmulpd %ymm0, %ymm5, %ymm5  # multiply by 1/3
    # Store to B[i..i+3], where i = r8+1
    leaq 8(%r13,%r8,8), %rax    # rax = B + (r8+1)*8 = B + r8*8 + 8
    vmovupd %ymm5, (%rax)       # store to B[i..i+3]
    addq %r9, %r8               # r8 += 4 (i += 4 in terms of 0-based offset)
    decq %rcx
    jnz .Lvector_loop1

.Lscalar1_start:
    # Scalar remainder for loop 1
    movq %r14, %rcx         # rcx = remainder count
    testq %rcx, %rcx
    jz .Linner2_start       # If no remainder, go to inner loop 2

    # Starting i = 1 + 4*vector_count
    movq %r15, %r8
    shlq $2, %r8
    incq %r8                # r8 = 1 + 4*vec_count (actual i index)

.Lscalar_loop1:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    leaq -8(%r12,%r8,8), %rax   # rax = A + (i-1)*8
    vmovsd (%rax), %xmm2        # A[i-1]
    vaddsd 8(%rax), %xmm2, %xmm2 # A[i-1] + A[i]
    vaddsd 16(%rax), %xmm2, %xmm2 # + A[i+1]
    vmulsd %xmm1, %xmm2, %xmm2  # /3
    leaq -8(%r13,%r8,8), %rax  # rax = B + (i-1)*8
    vmovsd %xmm2, 8(%rax)      # B[i] = result
    incq %r8                   # i++
    decq %rcx
    jnz .Lscalar_loop1

.Linner2_start:
    # === Inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ===
    # Same structure, but reads from B, writes to A
    movq %r15, %rcx
    testq %rcx, %rcx
    jz .Lscalar2_start

    xorq %r8, %r8
    movq $4, %r9

.Lvector_loop2:
    # For the i-th set of 4 elements (i = 1, 5, 9, ...):
    # Load B[i-1], B[i], B[i+1], B[i+2], B[i+3]
    # i-1 = r8+0, i = r8+1, i+1 = r8+2 etc.
    leaq (%r13,%r8,8), %rax     # rax = B + r8*8
    vmovupd (%rax), %ymm2       # ymm2 = B[i-1..i+2]
    vmovupd 8(%rax), %ymm3      # ymm3 = B[i..i+3]
    vmovupd 16(%rax), %ymm4     # ymm4 = B[i+1..i+4]
    vaddpd %ymm3, %ymm2, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmulpd %ymm0, %ymm5, %ymm5  # multiply by 1/3
    # Store to A[i..i+3], where i = r8+1
    leaq 8(%r12,%r8,8), %rax    # rax = A + (r8+1)*8 = A + r8*8 + 8
    vmovupd %ymm5, (%rax)       # store to A[i..i+3]
    addq %r9, %r8               # r8 += 4
    decq %rcx
    jnz .Lvector_loop2

.Lscalar2_start:
    movq %r14, %rcx
    testq %rcx, %rcx
    jz .Louter_continue

    movq %r15, %r8
    shlq $2, %r8
    incq %r8

.Lscalar_loop2:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    leaq -8(%r13,%r8,8), %rax   # rax = B + (i-1)*8
    vmovsd (%rax), %xmm2        # B[i-1]
    vaddsd 8(%rax), %xmm2, %xmm2 # B[i-1] + B[i]
    vaddsd 16(%rax), %xmm2, %xmm2 # + B[i+1]
    vmulsd %xmm1, %xmm2, %xmm2  # /3
    leaq -8(%r12,%r8,8), %rax  # rax = A + (i-1)*8
    vmovsd %xmm2, 8(%rax)      # A[i] = result
    incq %r8
    decq %rcx
    jnz .Lscalar_loop2

.Louter_continue:
    decq %rbx
    jmp .Louter_loop

.Ldone:
    # Restore stack and callee-saved registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
