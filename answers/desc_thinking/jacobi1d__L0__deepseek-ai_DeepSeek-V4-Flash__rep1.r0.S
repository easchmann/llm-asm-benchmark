.globl jacobi1d
.section .text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

# The routine performs tsteps iterations of:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
# for i = 1 to n-2 inclusive (n elements total, indices 0..n-1).

# We will use AVX for 4 doubles per operation.
# Since n may not be a multiple of 4, we'll handle a scalar tail.

# Registers:
#   rdi = tsteps (outer loop counter)
#   rsi = n
#   rdx = A base
#   rcx = B base
#   r8  = current step counter (0..tsteps-1)
#   r9  = index (i, temp)
#   xmm0 = 1.0/3.0 constant

# We will load A[i-1], A[i], A[i+1] as vectors and compute B[i] vector.
# Then similarly for the second loop.

# For simplicity, we'll process 4 elements at a time for the main body,
# and handle the remaining 1-3 elements with scalar code.

# Note: A and B are both written; boundaries 0 and n-1 remain unchanged.

jacobi1d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack (red zone is not enough for pushes)

    # Load 1/3.0 into xmm0 for division
    movsd .L_third(%rip), %xmm0
    # Broadcast to all 4 lanes
    vbroadcastsd %xmm0, %ymm0

    xorl %r8d, %r8d        # step counter = 0
    movq %rdi, %r13        # save tsteps in r13
    movq %rsi, %r14        # save n in r14
    movq %rdx, %r15        # save A base pointer
    movq %rcx, %rbp        # save B base pointer

.L_step_loop:
    cmpq %r13, %r8
    jge .L_done            # if step >= tsteps, exit

    # === First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ===
    # Process 4 elements at a time for i = 1,2,..., up to n-2 (inclusive)
    movq $1, %r9           # i = 1
    movq %r14, %rax
    subq $2, %rax          # n-2 (last i index)
    # If n <= 2? but n>=3, so n-2 >= 1
    # The number of i values is n-2.
    # We'll iterate i from 1 to n-2 step 4, then scalar tail.
    movq %rax, %r10        # n-2 global max i
    movq %r9, %r11         # current i vector start

    # If n-2 < 4, skip vector part
    cmpq $4, %rax
    jl .L_first_scalar

.L_first_vector:
    # Check if we have at least 4 more elements to vector
    leaq 3(%r11), %r12
    cmpq %r10, %r12
    jg .L_first_scalar     # if (i+3 > n-2) goto scalar

    # Load A[i-1] (lddqu doesn't exist, use aligned? we don't assume alignment)
    # Use vmovupd for unaligned loads
    leaq -1(%r15), %rdx    # A + (i-1)
    leaq (%rdx,%r11,8), %rdx  # A + (i-1)*8 = A + (i-1) elements? Actually we need scaling
    # Let's compute properly:
    movq %r15, %rdi
    leaq -1(%r11), %r12    # i-1
    shlq $3, %r12          # multiply by 8 (element size)
    addq %r12, %rdi        # address of A[i-1]
    vmovupd (%rdi), %ymm1

    leaq (%r15,%r11,8), %rdi   # A + i*8
    vmovupd (%rdi), %ymm2

    leaq 1(%r11), %r12
    leaq (%r15,%r12,8), %rdi
    vmovupd (%rdi), %ymm3

    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4   # multiply by 1/3

    # Store to B[i]
    leaq (%rbp,%r11,8), %rdi
    vmovupd %ymm4, (%rdi)

    addq $4, %r11
    jmp .L_first_vector

.L_first_scalar:
    # Process remaining i (from r11 to n-2)
    movq %r11, %r9
.L_first_scalar_loop:
    cmpq %r10, %r9
    jg .L_second_loop_start

    # Scalar computation:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq %r15, %rdi
    leaq -1(%r9), %r12
    shlq $3, %r12
    addq %r12, %rdi
    movsd (%rdi), %xmm1     # A[i-1]

    leaq (%r15,%r9,8), %rdi
    movsd (%rdi), %xmm2     # A[i]

    leaq 1(%r9), %r12
    leaq (%r15,%r12,8), %rdi
    movsd (%rdi), %xmm3     # A[i+1]

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2      # multiply by 1/3 (scalar)

    leaq (%rbp,%r9,8), %rdi
    movsd %xmm2, (%rdi)     # B[i]

    incq %r9
    jmp .L_first_scalar_loop

.L_second_loop_start:
    # === Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ===
    movq $1, %r9            # i = 1
    movq %r14, %rax
    subq $2, %rax           # n-2
    movq %rax, %r10         # max i
    movq %r9, %r11          # vector i

    cmpq $4, %rax
    jl .L_second_scalar

.L_second_vector:
    leaq 3(%r11), %r12
    cmpq %r10, %r12
    jg .L_second_scalar

    # Load B[i-1], B[i], B[i+1]
    leaq -1(%r11), %r12
    leaq (%rbp,%r12,8), %rdi
    vmovupd (%rdi), %ymm1

    leaq (%rbp,%r11,8), %rdi
    vmovupd (%rdi), %ymm2

    leaq 1(%r11), %r12
    leaq (%rbp,%r12,8), %rdi
    vmovupd (%rdi), %ymm3

    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4

    # Store to A[i]
    leaq (%r15,%r11,8), %rdi
    vmovupd %ymm4, (%rdi)

    addq $4, %r11
    jmp .L_second_vector

.L_second_scalar:
    movq %r11, %r9
.L_second_scalar_loop:
    cmpq %r10, %r9
    jg .L_end_inner

    leaq -1(%r9), %r12
    leaq (%rbp,%r12,8), %rdi
    movsd (%rdi), %xmm1     # B[i-1]

    leaq (%rbp,%r9,8), %rdi
    movsd (%rdi), %xmm2     # B[i]

    leaq 1(%r9), %r12
    leaq (%rbp,%r12,8), %rdi
    movsd (%rdi), %xmm3     # B[i+1]

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2

    leaq (%r15,%r9,8), %rdi
    movsd %xmm2, (%rdi)     # A[i]

    incq %r9
    jmp .L_second_scalar_loop

.L_end_inner:
    # Next step
    incq %r8
    jmp .L_step_loop

.L_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 8
.L_third:
    .double 1.0/3.0
