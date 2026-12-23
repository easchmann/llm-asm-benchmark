.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    # n_iters = n - 2 (interior elements count)
    movq %rsi, %r8
    subq $2, %r8

    # Check if n < 5 (need at least 3 interior for vectorization to make sense, but handle general case)
    # We'll use scalar for small n or SIMD for large n.
    cmpq $16, %r8
    jl .Lscalar_path

    # Vectorized path (AVX2)
    # We'll process 4 doubles at a time (YMM registers)
    movq %r8, %rax
    andq $-4, %rax          # rax = floor(n_iters / 4) * 4
    je .Lscalar_path        # If too small for 4 elements, fall back

    # Loop over tsteps
.Louter_vec:
    # For each timestep, do B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # then A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # A and B start at array + 1, process n_iters elements
    movq %rcx, %r9          # B pointer
    movq %rdx, %r10         # A pointer
    leaq 8(%rdx), %r11      # A + 1 (interior start)
    leaq 8(%rcx), %r12      # B + 1 (interior start)

    # Process B loop first
    xorl %r13d, %r13d       # i = 0
.LB_loop_vec:
    vmovupd (%r11,%r13,8), %ymm0   # A[i] (4 elements)
    vmovupd -8(%r11,%r13,8), %ymm1 # A[i-1]
    vmovupd 8(%r11,%r13,8), %ymm2  # A[i+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0     # divide by 3 (ymm3 = three)
    vmovupd %ymm0, (%r12,%r13,8)   # B[i] = result

    addq $4, %r13
    cmpq %rax, %r13
    jl .LB_loop_vec

    # Process A loop next
    xorl %r13d, %r13d       # reset i
.LA_loop_vec:
    vmovupd (%r12,%r13,8), %ymm0   # B[i]
    vmovupd -8(%r12,%r13,8), %ymm1 # B[i-1]
    vmovupd 8(%r12,%r13,8), %ymm2  # B[i+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)   # A[i] = result

    addq $4, %r13
    cmpq %rax, %r13
    jl .LA_loop_vec

    # Handle remainder (if n_iters not multiple of 4)
    movq %r8, %r14
    subq %rax, %r14         # remainder count
    je .Ldone_vec_outer?     # if zero, done with this tstep
    
    # Scalar remainder
    movq %r14, %r15
.LB_rem_scalar:
    movsd (%r11,%r13,8), %xmm0
    addsd -8(%r11,%r13,8), %xmm0
    addsd 8(%r11,%r13,8), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r12,%r13,8)
    incq %r13
    decq %r15
    jnz .LB_rem_scalar

    movq %r14, %r15
.LA_rem_scalar:
    movsd (%r12,%r13,8), %xmm0
    addsd -8(%r12,%r13,8), %xmm0
    addsd 8(%r12,%r13,8), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r11,%r13,8)
    incq %r13
    decq %r15
    jnz .LA_rem_scalar

    # Decrement tsteps
    decq %rdi
    jnz .Louter_vec
    jmp .Ldone

# Scalar path for small n or when n_iters < 16
.Lscalar_path:
    # Initialize ymm3 to value 3.0
    movq $3, %rax
    cvtsi2sdq %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Outer loop over tsteps
.Louter_scalar:
    movq %rcx, %r9          # B pointer
    movq %rdx, %r10         # A pointer
    leaq 8(%rdx), %r11      # A+1
    leaq 8(%rcx), %r12      # B+1

    # Process B
    xorl %r13d, %r13d
.LB_scalar:
    movsd (%r11,%r13,8), %xmm0
    addsd -8(%r11,%r13,8), %xmm0
    addsd 8(%r11,%r13,8), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r12,%r13,8)
    incq %r13
    cmpq %r8, %r13
    jl .LB_scalar

    # Process A
    xorl %r13d, %r13d
.LA_scalar:
    movsd (%r12,%r13,8), %xmm0
    addsd -8(%r12,%r13,8), %xmm0
    addsd 8(%r12,%r13,8), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r11,%r13,8)
    incq %r13
    cmpq %r8, %r13
    jl .LA_scalar

    # Decrement tsteps
    decq %rdi
    jnz .Louter_scalar

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %r10
    popq %r9
    popq %rbx
    popq %rbp
    ret

.size jacobi1d, .-jacobi1d
