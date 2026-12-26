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

    # Check if n_iters >= 4 for vectorization
    cmpq $4, %r8
    jl .Lscalar_path

    # Vectorized path (AVX2) - process 4 doubles at a time
    movq %r8, %rax
    andq $-4, %rax          # rax = floor(n_iters / 4) * 4
    je .Lscalar_path        # If too small for vectorization, fall back

    # Prepare divisor 3.0 in xmm3 (scalar) and ymm3 (vector)
    movq $3, %rax
    cvtsi2sdq %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Outer loop over tsteps
.Louter_vec:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    leaq 8(%rdx), %r11      # A+1 (interior start)
    leaq 8(%rcx), %r12      # B+1 (interior start)
    xorl %r13d, %r13d       # i = 0
.LB_loop_vec:
    vmovupd (%r11,%r13,8), %ymm0   # A[i]
    vmovupd -8(%r11,%r13,8), %ymm1 # A[i-1]
    vmovupd 8(%r11,%r13,8), %ymm2  # A[i+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r13,8)   # B[i]

    addq $4, %r13
    cmpq %rax, %r13
    jl .LB_loop_vec

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    xorl %r13d, %r13d       # reset i
.LA_loop_vec:
    vmovupd (%r12,%r13,8), %ymm0   # B[i]
    vmovupd -8(%r12,%r13,8), %ymm1 # B[i-1]
    vmovupd 8(%r12,%r13,8), %ymm2  # B[i+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)   # A[i]

    addq $4, %r13
    cmpq %rax, %r13
    jl .LA_loop_vec

    # Handle remainder (if n_iters not multiple of 4)
    movq %r8, %r14
    subq %rax, %r14         # remainder count
    je .Lnext_tstep_vec     # if zero, continue to next timestep
    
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

.Lnext_tstep_vec:
    decq %rdi
    jnz .Louter_vec
    jmp .Ldone

# Scalar path for small n
.Lscalar_path:
    # Prepare divisor 3.0
    movq $3, %rax
    cvtsi2sdq %rax, %xmm3

    # Outer loop over tsteps
.Louter_scalar:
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
