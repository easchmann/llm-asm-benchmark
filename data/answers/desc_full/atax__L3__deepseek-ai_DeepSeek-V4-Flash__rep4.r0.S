    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # alignment

    movq    %rdi, %r15          # r15 = m
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r12          # r12 = x
    movq    %r8, %rbp           # rbp = y
    movq    %r9, %rbx           # rbx = tmp

    # Step 1: tmp = A * x
    # for i in 0..m-1:
    #   sum = 0
    #   for j in 0..n-1:
    #     sum += A[i*n + j] * x[j]
    #   tmp[i] = sum
    
    xorl    %edi, %edi          # i = 0
.Ltmp_outer:
    cmpq    %r15, %rdi
    jge     .Ltmp_done_outer

    xorpd   %xmm0, %xmm0        # sum = 0 (scalar accumulator)
    xorl    %esi, %esi          # j = 0

    # If n >= 4, use AVX2 vectorization
    cmpq    $4, %r14
    jl      .Ltmp_scalar_loop

.Ltmp_vec_loop:
    # Process 4 doubles at a time
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = i*n
    addq    %rsi, %rax          # rax = i*n + j
    leaq    (%r13,%rax,8), %rcx # ptr to A[i,j]
    leaq    (%r12,%rsi,8), %rdx # ptr to x[j]

    vmovupd (%rcx), %ymm1       # load A[i,j..j+3]
    vmovupd (%rdx), %ymm2       # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1 # multiply element-wise
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate

    addq    $4, %rsi
    leaq    (%r14,%r14,2), %rax # n*3
    leaq    (%rax,%r14), %rax   # n*4
    cmpq    %rax, %rsi
    jl      .Ltmp_vec_loop

    # Reduce ymm0 to scalar sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper

    # Handle remaining elements (0..3)
    cmpq    %r14, %rsi
    jge     .Ltmp_store

.Ltmp_scalar_loop:
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    leaq    (%r13,%rax,8), %rcx
    leaq    (%r12,%rsi,8), %rdx
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .Ltmp_scalar_loop

.Ltmp_store:
    movsd   %xmm0, (%rbx,%rdi,8)
    incq    %rdi
    jmp     .Ltmp_outer

.Ltmp_done_outer:

    # Step 2: y = A^T * tmp
    # for j in 0..n-1:
    #   y[j] = 0
    #   for i in 0..m-1:
    #     y[j] += A[i*n + j] * tmp[i]
    #   store y[j]

    xorl    %edi, %edi          # j = 0

.Ly_outer:
    cmpq    %r14, %rdi
    jge     .Ly_done_outer

    xorpd   %xmm0, %xmm0        # sum = 0
    xorl    %esi, %esi          # i = 0

    # Vectorized version for m >= 4
    cmpq    $4, %r15
    jl      .Ly_scalar_loop

.Ly_vec_loop:
    # Process 4 rows at a time
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdi, %rax          # rax = i*n + j
    leaq    (%r13,%rax,8), %rcx # ptr to A[i,j]
    leaq    (%rbx,%rsi,8), %rdx # ptr to tmp[i]

    vmovupd (%rcx), %ymm1       # load A[i,j..i+3,j] (but not contiguous!)
    # Actually we need A[i*n+j], A[(i+1)*n+j], ... which are strided.
    # Use gather or scalar approach. Let's use scalar for simplicity here.

    # Fall back to scalar
    vzeroupper
    jmp     .Ly_scalar_loop

.Ly_scalar_loop:
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdi, %rax
    leaq    (%r13,%rax,8), %rcx
    leaq    (%rbx,%rsi,8), %rdx
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    cmpq    %r15, %rsi
    jl      .Ly_scalar_loop

    vmovsd  %xmm0, (%rbp,%rdi,8)   # y[j] = sum
    incq    %rdi
    jmp     .Ly_outer

.Ly_done_outer:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size atax, .-atax
