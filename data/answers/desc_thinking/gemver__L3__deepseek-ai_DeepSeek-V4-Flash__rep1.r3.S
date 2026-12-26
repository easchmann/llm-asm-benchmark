.globl gemver
.text

# void gemver(long n, double alpha, double beta, 
#             double *A, const double *u1, const double *v1, 
#             const double *u2, const double *v2, 
#             double *w, double *x, const double *y, const double *z)
#
# System V x86-64 registers:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   16(%rsp) = w, 24(%rsp) = x, 32(%rsp) = y, 40(%rsp) = z

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r14        # n
    movsd %xmm0, %xmm14    # alpha
    movsd %xmm1, %xmm15    # beta
    movq %rsi, %r12        # A
    movq %rdx, %r13        # u1
    movq %rcx, %rbx        # v1
    movq %r8, %r15         # u2
    movq %r9, %r11         # v2

    # Load stack arguments
    movq 16(%rbp), %r10    # w
    movq 24(%rbp), %r9     # x
    movq 32(%rbp), %r8     # y
    movq 40(%rbp), %rdx    # z

    # Step 1: A += u1 * v1^T + u2 * v2^T  (outer products)
    xorq %rax, %rax        # i = 0
    test %r14, %r14
    jz outer_done
outer_i:
    # Broadcast u1[i] and u2[i]
    movsd (%r13,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm4
    movsd (%r15,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm5

    # Compute row pointer: A + i*n*8
    movq %rax, %rcx
    imulq %r14, %rcx
    leaq (%r12,%rcx,8), %rsi

    xorq %rcx, %rcx        # j = 0
inner_j:
    # Load v1[j] and v2[j]
    movsd (%rbx,%rcx,8), %xmm6
    vbroadcastsd %xmm6, %ymm6
    movsd (%r11,%rcx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    vmovsd (%rsi,%rcx,8), %xmm0
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm5, %ymm7, %ymm0
    vmovsd %xmm0, (%rsi,%rcx,8)

    incq %rcx
    cmpq %r14, %rcx
    jl inner_j
    incq %rax
    cmpq %r14, %rax
    jl outer_i
outer_done:

    # Step 2: compute t = A^T * y  (allocate n doubles on stack)
    movq %r14, %rax
    movq %rax, %rcx
    shlq $3, %rcx          # n*8 bytes
    subq %rcx, %rsp
    movq %rsp, %rdi        # t pointer (must be aligned, n*8 keeps alignment if n odd we may need padding)
    
    # Ensure alignment for possible vector ops, but we'll use scalar
    xorq %rax, %rax        # i = 0
    test %r14, %r14
    jz L2_done
L2_i:
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorq %rcx, %rcx        # j = 0
L2_j:
    # A[j*n + i] * y[j]
    movq %r12, %rdx
    movq %rcx, %rsi
    imulq %r14, %rsi
    addq %rax, %rsi
    movsd (%rdx,%rsi,8), %xmm1  # A[j*n+i]
    movsd (%r8,%rcx,8), %xmm2   # y[j]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq %rcx
    cmpq %r14, %rcx
    jl L2_j
L2_jdone:
    movsd %xmm0, (%rdi,%rax,8)  # t[i] = sum
    incq %rax
    cmpq %r14, %rax
    jl L2_i
L2_done:

    # Step 3: x = beta * t + z
    xorq %rax, %rax
    test %r14, %r14
    jz L3_done
L3_i:
    movsd (%rdi,%rax,8), %xmm0   # t[i]
    vmulsd %xmm15, %xmm0, %xmm0  # beta * t[i]
    movsd (%rdx,%rax,8), %xmm1   # z[i]
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r9,%rax,8)    # x[i] = beta*t[i] + z[i]
    incq %rax
    cmpq %r14, %rax
    jl L3_i
L3_done:

    # Step 4: w = alpha * A * x_new + w
    xorq %rax, %rax
    test %r14, %r14
    jz L4_done
L4_i:
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xorq %rcx, %rcx              # j = 0
L4_j:
    # A[i*n+j] * x[j]
    movq %r12, %rdx
    movq %rax, %rsi
    imulq %r14, %rsi
    addq %rcx, %rsi
    movsd (%rdx,%rsi,8), %xmm1   # A[i*n+j]
    movsd (%r9,%rcx,8), %xmm2    # x[j]  (updated x)
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq %rcx
    cmpq %r14, %rcx
    jl L4_j
L4_jdone:
    vmulsd %xmm14, %xmm0, %xmm0  # alpha * sum
    movsd (%r10,%rax,8), %xmm1   # w[i]
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    incq %rax
    cmpq %r14, %rax
    jl L4_i
L4_done:

    # Restore stack and return
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
