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
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    
    xorl    %edi, %edi          # i = 0
.Ltmp_outer:
    cmpq    %r15, %rdi
    jge     .Ltmp_done_outer

    xorpd   %xmm0, %xmm0        # sum = 0
    xorl    %esi, %esi          # j = 0
    
    # Compute base pointer for row i
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = i*n
    leaq    (%r13,%rax,8), %r10 # r10 = &A[i*n]
    
    # Vectorized loop over j in steps of 4
    cmpq    $4, %r14
    jl      .Ltmp_scalar_loop
    
.Ltmp_vec_loop:
    leaq    (%r10,%rsi,8), %rcx # ptr to A[i*n+j]
    leaq    (%r12,%rsi,8), %rdx # ptr to x[j]
    
    vmovupd (%rcx), %ymm1       # load 4 A elements
    vmovupd (%rdx), %ymm2       # load 4 x elements
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %rsi
    movq    %r14, %rax
    subq    $4, %rax
    cmpq    %rax, %rsi
    jl      .Ltmp_vec_loop

    # Reduce ymm0 to scalar sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper

    # Handle remaining elements (if any)
    cmpq    %r14, %rsi
    jge     .Ltmp_store

.Ltmp_scalar_loop:
    leaq    (%r10,%rsi,8), %rcx
    leaq    (%r12,%rsi,8), %rdx
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .Ltmp_scalar_loop

.Ltmp_store:
    movsd   %xmm0, (%rbx,%rdi,8)  # tmp[i] = sum
    incq    %rdi
    jmp     .Ltmp_outer

.Ltmp_done_outer:

    # Step 2: y = A^T * tmp
    # for j in 0..n-1:
    #   y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    
    xorl    %edi, %edi          # j = 0

.Ly_outer:
    cmpq    %r14, %rdi
    jge     .Ly_done_outer

    xorpd   %xmm0, %xmm0        # sum = 0
    xorl    %esi, %esi          # i = 0

    # Vectorized loop over i in steps of 4
    cmpq    $4, %r15
    jl      .Ly_scalar_loop

.Ly_vec_loop:
    # For column j, we need A[i*n+j] for i = esi, esi+1, esi+2, esi+3
    # These are strided by n elements (n*8 bytes)
    
    # Load 4 tmp values
    leaq    (%rbx,%rsi,8), %rdx
    vmovupd (%rdx), %ymm2       # tmp[i..i+3]
    
    # Load 4 A values from column j at rows i..i+3
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdi, %rax          # rax = i*n + j
    leaq    (%r13,%rax,8), %rcx # &A[i*n+j]
    vmovupd (%rcx), %ymm1       # but this loads contiguous A[i*n+j], A[i*n+j+1], ... WRONG!
    
    # Need to use gather or scalar. Since we can't gather on AVX2 for 256-bit easily,
    # let's use scalar loop for correctness.
    vzeroupper
    jmp     .Ly_scalar_loop

.Ly_scalar_loop:
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdi, %rax
    leaq    (%r13,%rax,8), %rcx # &A[i*n+j]
    leaq    (%rbx,%rsi,8), %rdx # &tmp[i]
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    cmpq    %r15, %rsi
    jl      .Ly_scalar_loop

.Ly_store:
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
