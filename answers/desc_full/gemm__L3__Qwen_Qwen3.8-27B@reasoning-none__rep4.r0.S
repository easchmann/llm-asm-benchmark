    .file "gemm.S"
    .globl gemm
    .text
    .p2align 4

# Function signature:
# void gemm(long ni, long nj, long nk, double alpha, double beta, 
#           double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8 = A
#   %r9 = B

    .section .rodata
    .align 8
    .quad 0

    .text
    .p2align 4

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    # Save the arguments that will be clobbered
    movq    %rdi, %r12   # ni
    movq    %rsi, %r13   # nj
    movq    %rdx, %r14   # nk
    movq    %rcx, %r15   # C
    movq    %r8,  %rbx   # A
    movq    %r9,  %rax   # B

    # alpha in %xmm0, beta in %xmm1
    # We'll keep them in registers throughout

    # Handle edge cases: if ni, nj, or nk is 0, just return
    cmpq    $0, %r12
    je      .Lreturn
    cmpq    $0, %r13
    je      .Lreturn
    cmpq    $0, %r14
    je      .Lreturn

    # Main loop over i (rows of A and C)
    # i = 0 to ni-1
    xorq    %rcx, %rcx   # i = 0 (reusing %rcx since we saved C to %r15)

.Li_loop:
    # For each i, compute for j = 0 to nj-1
    xorq    %rdx, %rdx   # j = 0 (reusing %rdx)

.Lj_loop:
    # c = beta * C[i][j]
    # C[i][j] is at C + i*nj + j
    # Compute address: %r15 + i*nj + j

    # We need to compute i*nj. Let's use %rdi for i, %rsi for j temporarily
    # Actually, let's set up registers more carefully
    # %r12 = ni, %r13 = nj, %r14 = nk, %r15 = C, %rbx = A, %rax = B

    # Let's use %rdi = i, %rsi = j for the current iteration
    movq    %rcx, %rdi   # %rdi = i
    movq    %rdx, %rsi   # %rsi = j

    # Load C[i][j]: C + i*nj + j
    # i*nj + j = %rdi * %r13 + %rsi
    leaq    (,%rdi,8), %rax   # This is wrong, let me redo this

    # Let me use a cleaner approach with explicit address calculations
    # I'll use separate scratch registers

    # Recompute: let's use %r10 for i, %r11 for j to avoid confusion
    # Actually, let me restart with cleaner register allocation

    # Let me rewrite the whole thing more carefully

    # First, let me set up:
    # %r12 = ni, %r13 = nj, %r14 = nk
    # %r15 = C, %rbx = A, %rax = B
    # %xmm0 = alpha, %xmm1 = beta
    # Loop variables: I'll use %r10 for i, %r11 for j

    # But I already started using %rcx for i and %rdx for j. Let me continue with that.
    # %rcx = i, %rdx = j

    # Load C[i][j]
    # Address: C + i*nj + j = %r15 + i*%r13 + %rdx
    # i*%r13: 
    movq    %rcx, %r10
    imulq   %r13, %r10
    addq    %rdx, %r10
    leaq    (%r15,%r10,8), %r11
    movsd   (%r11), %xmm2   # %xmm2 = C[i][j]
    mulsd   %xmm1, %xmm2    # %xmm2 = beta * C[i][j]

    # Now compute sum = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # Initialize accumulator
    xorpd   %xmm3, %xmm3   # %xmm3 = 0.0 (accumulator)

    # k loop
    xorq    %r8, %r8       # k = 0

.Lk_loop:
    # A[i][k] is at A + i*nk + k
    # Address: A + i*nk + k = %rbx + %rcx*%r14 + %r8
    movq    %rcx, %r10
    imulq   %r14, %r10
    addq    %r8, %r10
    leaq    (%rbx,%r10,8), %r11
    movsd   (%r11), %xmm4   # %xmm4 = A[i][k]

    # B[k][j] is at B + k*nj + j
    # Address: B + k*nj + j = %rax + %r8*%r13 + %rdx
    movq    %r8, %r10
    imulq   %r13, %r10
    addq    %rdx, %r10
    leaq    (%rax,%r10,8), %r11
    movsd   (%r11), %xmm5   # %xmm5 = B[k][j]

    # Multiply and add
    mulsd   %xmm4, %xmm5    # %xmm5 = A[i][k] * B[k][j]
    addsd   %xmm5, %xmm3    # %xmm3 += A[i][k] * B[k][j]

    # Increment k
    incq    %r8
    cmpq    %r14, %r8
    jl      .Lk_loop

    # %xmm3 = sum_{k} A[i][k] * B[k][j]
    # result = alpha * %xmm3 + %xmm2 (which is beta * C[i][j])
    mulsd   %xmm0, %xmm3    # %xmm3 = alpha * sum
    addsd   %xmm2, %xmm3    # %xmm3 = alpha * sum + beta * C[i][j]

    # Store to C[i][j]
    movq    %rcx, %r10
    imulq   %r13, %r10
    addq    %rdx, %r10
    leaq    (%r15,%r10,8), %r11
    movsd   %xmm3, (%r11)

    # Increment j
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lj_loop

    # Increment i
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Li_loop

.Lreturn:
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
