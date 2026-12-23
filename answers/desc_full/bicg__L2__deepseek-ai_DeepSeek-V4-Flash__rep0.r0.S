.globl bicg
.text

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   8(%rbp) = r

bicg:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    # Save registers
    movq  %rdi, %r10      # m
    movq  %rsi, %r11      # n
    movq  %rdx, %rbx      # A
    movq  %rcx, %r12      # s
    movq  %r8,  %r13      # q
    movq  %r9,  %r14      # p
    movq  16(%rbp), %r15  # r

    # Initialize s vector to zero
    xorl  %eax, %eax
    testq %r10, %r10
    jle   .init_s_done
.init_s_loop:
    movsd %xmm0, (%r12,%rax,8)
    incq  %rax
    cmpq  %r10, %rax
    jl    .init_s_loop
.init_s_done:

    # Initialize q vector to zero
    xorl  %eax, %eax
    testq %r11, %r11
    jle   .init_q_done
.init_q_loop:
    movsd %xmm0, (%r13,%rax,8)
    incq  %rax
    cmpq  %r11, %rax
    jl    .init_q_loop
.init_q_done:

    # Compute s = A^T * r
    # For each j in [0, m):
    #   s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    xorq  %rcx, %rcx          # j = 0
.s_outer_loop:
    cmpq  %r10, %rcx
    jge   .s_done

    # For each j, compute sum using SIMD over i
    xorpd %xmm5, %xmm5        # sum = 0.0
    xorq  %rax, %rax          # i = 0
    # Check if we can vectorize by 4
    movq  %r11, %rdx
    andq  $-4, %rdx           # number of full vectors
    testq %rdx, %rdx
    jle   .s_scalar_remainder

.s_vector_loop:
    # Load 4 r values
    movupd (%r15,%rax,8), %xmm0
    movupd 16(%r15,%rax,8), %xmm1

    # Load 4 A values: A[i*m + j] for i..i+3
    # Compute index: i*m + j
    movq  %rax, %rdx
    imulq %r10, %rdx
    addq  %rcx, %rdx
    movupd (%rbx,%rdx,8), %xmm2
    movupd 16(%rbx,%rdx,8), %xmm3

    # Multiply and add
    mulpd %xmm0, %xmm2
    mulpd %xmm1, %xmm3
    addpd %xmm2, %xmm5
    addpd %xmm3, %xmm5

    # Advance i by 4
    addq  $4, %rax
    cmpq  %rdx_orig, %rax
    jl    .s_vector_loop

.s_scalar_remainder:
    # Handle remaining elements (if n % 4 != 0)
    movq  %r11, %rdx
    andq  $3, %rdx
    testq %rdx, %rdx
    jle   .s_store

.s_scalar_loop:
    movq  %rax, %rdx
    imulq %r10, %rdx
    addq  %rcx, %rdx
    movsd (%rbx,%rdx,8), %xmm0
    mulsd (%r15,%rax,8), %xmm0
    addsd %xmm0, %xmm5
    incq  %rax
    decq  %rdx
    jnz   .s_scalar_loop

.s_store:
    # Horizontal sum of xmm5 (contains up to 4 partial sums)
    # We have 2 doubles in xmm5 (low and high) from the vector part, plus scalar additions
    movapd %xmm5, %xmm6
    unpckhpd %xmm5, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, (%r12,%rcx,8)

    incq  %rcx
    jmp   .s_outer_loop
.s_done:

    # Compute q = A * p
    # For each i in [0, n):
    #   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    xorq  %rcx, %rcx          # i = 0
.q_outer_loop:
    cmpq  %r11, %rcx
    jge   .q_done

    xorpd %xmm5, %xmm5        # sum = 0.0
    xorq  %rax, %rax          # j = 0
    # Vectorize by 4
    movq  %r10, %rdx
    andq  $-4, %rdx
    testq %rdx, %rdx
    jle   .q_scalar_remainder

.q_vector_loop:
    # Load 4 p values
    movupd (%r14,%rax,8), %xmm0
    movupd 16(%r14,%rax,8), %xmm1

    # Load 4 A values: A[i*m + j]
    movq  %rcx, %rdx
    imulq %r10, %rdx
    addq  %rax, %rdx
    movupd (%rbx,%rdx,8), %xmm2
    movupd 16(%rbx,%rdx,8), %xmm3

    # Multiply and add
    mulpd %xmm0, %xmm2
    mulpd %xmm1, %xmm3
    addpd %xmm2, %xmm5
    addpd %xmm3, %xmm5

    addq  $4, %rax
    cmpq  %rdx_orig, %rax
    jl    .q_vector_loop

.q_scalar_remainder:
    movq  %r10, %rdx
    andq  $3, %rdx
    testq %rdx, %rdx
    jle   .q_store

.q_scalar_loop:
    movq  %rcx, %rdx
    imulq %r10, %rdx
    addq  %rax, %rdx
    movsd (%rbx,%rdx,8), %xmm0
    mulsd (%r14,%rax,8), %xmm0
    addsd %xmm0, %xmm5
    incq  %rax
    decq  %rdx
    jnz   .q_scalar_loop

.q_store:
    # Horizontal sum
    movapd %xmm5, %xmm6
    unpckhpd %xmm5, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, (%r13,%rcx,8)

    incq  %rcx
    jmp   .q_outer_loop
.q_done:

    # Restore registers and return
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    # Restore proper register for vector loop
    .equ rdx_orig, %r11
